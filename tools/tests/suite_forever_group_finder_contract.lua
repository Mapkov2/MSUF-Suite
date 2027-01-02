local root = assert(arg[1], "Suite root required")
ChatFrameUtil = {} -- Forever 1.60.1 loads the base table without the masking helpers.
securecallfunction = function(callback, ...) return callback(...) end
local events, hooks, frames, buttons, faded = {}, {}, {}, {}, {}
local surfaces, checked, deferred, textTracked = {}, {}, {}, {}
local inCombat = false
InCombatLockdown = function() return inCombat end
local categoryEnabled = true
local mockEventFrame
ScrollBoxListMixin = { Event = { OnInitializedFrame = "initialized", OnReleasedFrame = "released",
    OnDataProviderReassigned = "reassigned", OnUpdate = "updated" } }
local function ScrollBox()
    local box = { callbacks = {}, rows = {} }
    function box:RegisterCallback(event, callback, token)
        self.callbacks[event] = self.callbacks[event] or {}
        self.callbacks[event][token] = callback
    end
    function box:UnregisterCallback(event, token)
        local subscribers = self.callbacks[event]
        if not subscribers then return end
        subscribers[token] = nil
        if not next(subscribers) then self.callbacks[event] = nil end
    end
    function box:Emit(event, ...)
        for token, callback in pairs(self.callbacks[event] or {}) do callback(token, ...) end
    end
    function box:ForEachFrame(callback)
        for _, row in ipairs(self.rows) do callback(row) end
    end
    -- CallbackRegistry passes the registration owner first.
    function box:Initialize(row, elementData)
        row.elementData = elementData or row.elementData or {}
        row.GetElementData = function(self) return self.elementData end
        self:Emit("initialized", row, row.elementData)
    end
    return box
end

local childFrames = {}
function CreateFrame(_, _, parent)
    local frame = { events = {}, scripts = {}, shown = true }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, script) self.scripts[name] = script end
    -- Owned child frames are parented after creation.
    assert(parent == nil, "an owned frame was created with a parent (Forever SmartNavigation hook)")
    function frame:SetParent(newParent)
        self.parent = newParent
        childFrames[#childFrames + 1] = self
    end
    function frame:SetPoint(point, relative, anchor, x, y)
        self[point] = { relative, anchor, x, y }
    end
    function frame:SetAllPoints(relative) self.allPoints = relative end
    function frame:SetFrameLevel(level) self.level = level end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:CreateTexture()
        local texture = { anchors = {} }
        function texture:SetTexture(path) self.path = path end
        function texture:SetDesaturated(value) self.desaturated = value end
        function texture:SetVertexColor(r, g, b) self.color = { r, g, b } end
        function texture:ClearAllPoints() self.anchors = {} end
        function texture:SetPoint(_, relative) self.anchors[#self.anchors + 1] = relative end
        self.ring = texture
        return texture
    end
    -- The adapter's own event frame is the first frame created at load.
    mockEventFrame = mockEventFrame or frame
    return frame
end
function hooksecurefunc(name, method, callback)
    if type(name) == "table" then
        hooks[name] = hooks[name] or {}
        assert(hooks[name][method] == nil, "duplicate group finder method hook")
        hooks[name][method] = callback
        local original = name[method]
        name[method] = function(self, ...)
            original(self, ...)
            callback(self, ...)
        end
    else
        assert(hooks[name] == nil, "duplicate group finder hook")
        hooks[name] = method
    end
end

local namespace = {
    Client = { isForever = true, HasAddOn = function(name)
        assert(name == "Blizzard_GroupFinder_VanillaStyle")
        return true
    end },
    IsCombatLocked = function() return inCombat end,
    GenericWindows = {
        IsCategoryEnabled = function(category)
            assert(category == "group")
            return categoryEnabled
        end,
        ApplyFrame = function(frame, owner, mode)
            frames[frame] = { owner = owner, role = mode.role, depth = mode.maxDepth }
            return true
        end,
        Disable = function(owner)
            for frame, state in pairs(frames) do
                if state.owner == owner then frames[frame] = nil end
            end
            return true
        end,
    },
    ControlSkin = {
        ApplyButton = function(button, owner, spec)
            assert(not inCombat or not (button.IsProtected and button:IsProtected()), "protected button paint during combat")
            if button.objectType == "Frame" then return nil, "invalid button" end
            buttons[button] = { owner = owner, role = spec.role, regions = spec.regions }
            textTracked[button] = true
            surfaces[button] = { spec = spec, visible = true }
            return true
        end,
        ApplyTab = function(tab, owner, spec)
            buttons[tab] = { owner = owner, role = spec.role }
        end,
        ApplySearchBox = function(box, owner, spec)
            buttons[box] = { owner = owner, role = spec.role }
        end,
    },
    Cosmetics = {
        Fade = function(region, owner) faded[region] = owner end,
        FadeNineSlice = function() end,
        SuppressVertexAlpha = function(region, owner) faded[region] = owner end,
    },
    BlizzardYellow = { TrackFrame = function(frame) textTracked[frame] = true end },
    Surface = {
        Attach = function(frame, spec)
            assert(not inCombat or not (frame.IsProtected and frame:IsProtected()), "protected surface paint during combat")
            local function Region()
                local region = { anchors = {} }
                function region:ClearAllPoints() self.anchors = {} end
                function region:SetPoint(_, relative) self.anchors[#self.anchors + 1] = relative end
                function region:SetDrawLayer(layer) self.layer = layer end
                return region
            end
            surfaces[frame] = { spec = spec, visible = true, fill = Region(), edge = Region() }
            return surfaces[frame]
        end,
        SetActive = function(frame, active)
            assert(not inCombat or not (frame.IsProtected and frame:IsProtected()), "protected selection paint during combat")
            assert(surfaces[frame], "selection has no surface")
            surfaces[frame].active = active
        end,
        SetVisible = function(frame, visible)
            if surfaces[frame] then surfaces[frame].visible = visible end
        end,
    },
    Checkmarks = { TrackFrame = function(frame) checked[frame] = true end },
    Registry = { AddListener = function() end },
    Theme = { GetColor = function() return 0.25, 0.5, 0.75, 1 end },
    CombatGate = {
        Cancel = function(key) deferred[key] = nil end,
        RunOrDefer = function(key, callback)
            if inCombat then deferred[key] = callback return false, "combat" end
            return callback()
        end,
    },
}
namespace.Surface.Ensure = namespace.Surface.Attach

-- The real guards and ScrollBox row helpers.
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", namespace)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterKit.lua"))("MSUF_Suite_Skin", namespace)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/SharedChrome.lua"))("MSUF_Suite_Skin", namespace)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/ForeverGroupFinderBrowse.lua"))("MSUF_Suite_Skin", namespace)
assert(loadfile(arg[2] or root .. "/MSUF_Suite_Skin/Adapters/ForeverGroupFinder.lua"))(
    "MSUF_Suite_Skin", namespace)
local adapter = assert(namespace.ForeverGroupFinder)
inCombat = true
local applied, state = adapter.Apply()
assert(applied and state == "waiting" and mockEventFrame.events.ADDON_LOADED,
    "combat startup lost later native ADDON_LOADED")
inCombat = false

-- Blizzard_GroupFinder_VanillaStyle as of Forever 1.60.1.70009: the role strip's
-- background has no parentKey (only its atlas names it), the insets carry
-- CustomBG plus a Border, and browse, activity and Who lists gained a stone
-- header (Bg) and two scroll lines.
local function Texture(atlas)
    return { GetAtlas = function() return atlas end, shown = false,
        IsShown = function(self) return self.shown end,
        SetShown = function(self, shown) self.shown = shown end }
end
local function Button()
    local normal = Texture()
    return { Background = Texture(), Icon = Texture(),
        GetNormalTexture = function() return normal end }
end
local function SideTab(selected)
    return { objectType = "Frame", Background = Texture(), Icon = Texture(), Mask = Texture(),
        SelectedTexture = Texture(), HighlightTexture = Texture(), TabGlow = Texture(),
        SetChecked = function(self, value) self.SelectedTexture:SetShown(value) end,
        initiallySelected = selected }
end
local function SelectionBehavior()
    return { selections = {}, IsSelected = function(self, row)
        return self.selections[row:GetElementData()] == true
    end }
end
local roleArt, roleIcon = Texture("groupfinder-roles-background"), Texture("groupfinder-icon-role-large-tank")
local cardArt, cardLabel = {}, {}
local card = { Icon = cardArt, Cover = {}, Label = cardLabel, HighlightTexture = {} }
local chosen, sounds = nil, 0
local categoryNames = { "Dungeons", "Quests & Zones", "Battlegrounds", "Custom" }
local categoryCards = { card }
for index, name in ipairs(categoryNames) do
    local button = categoryCards[index] or { Icon = {}, Cover = {}, Label = {}, HighlightTexture = {} }
    button.Label.text = name
    button.OnClick = function()
        chosen = name
        sounds = sounds + 1
    end
    categoryCards[index] = button
end
local rolesSection = { GetRegions = function() return roleArt, roleIcon end }
local listingInset = { CustomBG = {}, Border = {} }
local divider = {}
local activityView = { BarTop = {}, BarMiddle = {}, PlayStyleDropdown = Button(), VoiceChatDropdown = Button(),
    ScrollBar = {}, ScrollBox = ScrollBox(), Comment = { EditBox = {}, NineSlice = {} },
    LevelRangesCheckbox = { Checkbox = {} } }
local browseInset = { CustomBG = {}, Border = {} }
local whoFilter = { Background = {} }
_G.LFGParentFrame = { Tab1 = {}, Tab2 = {}, Tab3 = {},
    ListingTab = SideTab(false), BrowsingTab = SideTab(true), WhoListingTab = SideTab(false) }
for _, key in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
    local tab = _G.LFGParentFrame[key]
    tab:SetChecked(tab.initiallySelected)
end
_G.LFGListingFrame = {
    RolesSection = rolesSection,
    Inset = listingInset,
    DividerFrame = { Divider = divider },
    ActivityView = activityView,
    CategoryView = { CategoryButtons = categoryCards },
    BackButton = Button(), PostButton = Button(),
    GroupRoleButtons = { RolePollButton = Button(), RoleDropdown = Button(), RoleIcon = Button() },
    SoloRoleButtons = { RoleButtons = { Button(), Button(), Button() } },
    NewPlayerFriendlyButton = Button(),
}
-- Owned icon textures the adapter creates on the role buttons.
local function CreateOwnedTexture(self)
    local texture = { owner = self }
    function texture:SetPoint() end
    function texture:SetAtlas(atlas) self.atlas = atlas end
    function texture:SetSize(width) self.size = width end
    function texture:Show() self.visible = true end
    function texture:Hide() self.visible = false end
    self.ownedTextures = (self.ownedTextures or 0) + 1
    return texture
end
for index, role in ipairs(_G.LFGListingFrame.SoloRoleButtons.RoleButtons) do
    role.CheckButton, role.cover = {}, {}
    role.roleID = ({ "TANK", "HEALER", "DAMAGER" })[index]
    role.CreateTexture = CreateOwnedTexture
end
local grouped = _G.LFGListingFrame.GroupRoleButtons.RoleIcon
grouped.roleID, grouped.CreateTexture = "TANK", CreateOwnedTexture
_G.LFGListingRoleIcon_UpdateRoleTexture = function() end
local newPlayerButton = _G.LFGListingFrame.NewPlayerFriendlyButton
local newcomerBadge = Texture("newplayerchat-chaticon-newcomer")
newPlayerButton.CheckButton, newPlayerButton.CreateTexture = {}, CreateOwnedTexture
newPlayerButton.GetRegions = function(self) return newcomerBadge, adapter.flatIcons[self] end
_G.LFGBrowseFrame = { BackgroundArt = {}, Bg = {}, BarTop = {}, BarMiddle = {},
    Inset = browseInset, ScrollBox = ScrollBox(), ScrollBar = {}, CategoryDropdown = Button(),
    ActivityDropdown = Button(), OptionsButton = Button(), RefreshButton = Button(), SendMessageButton = Button(),
    GroupInviteButton = Button(), selectionBehavior = SelectionBehavior() }
_G.LFGWhoListFrame = { BackgroundArt = {}, headerBackground = {}, insideFrame = {},
    BarTop = {}, BarMiddle = {}, FilterDropdown = whoFilter, ScrollBox = ScrollBox(),
    ScrollBar = {}, WhoSearch = Button(), EditBox = {} }
-- The big eye portrait (LFGEyeBigTemplate) bakes a stone ring into its art.
_G.LFGParentFramePortrait = { GetFrameLevel = function() return 5 end }
_G.LFGListingCategorySelection_UpdateCategoryButtons = function() end
_G.LFGBrowseSearchEntry_SetSelection = function(row, selected)
    -- The native selection callback fires after the model has changed.
    _G.LFGBrowseFrame.selectionBehavior.selections[row:GetElementData()] = selected
    row.Selected:SetShown(selected)
end
mockEventFrame.scripts.OnEvent(mockEventFrame, "ADDON_LOADED", "Other")
assert(mockEventFrame.events.ADDON_LOADED and next(frames) == nil)
mockEventFrame.scripts.OnEvent(mockEventFrame, "ADDON_LOADED",
    "Blizzard_GroupFinder_VanillaStyle")
assert(not mockEventFrame.events.ADDON_LOADED)
assert(frames[_G.LFGParentFrame].role == "shell"
    and frames[_G.LFGListingFrame].role == "panel"
    and frames[_G.LFGBrowseFrame].role == "panel"
    and frames[_G.LFGWhoListFrame].role == "panel")
assert(faded[roleArt] and not faded[roleIcon]
    and textTracked[card] and not buttons[card] and not faded[cardArt] and not faded[cardLabel],
    "decorative LFG art or semantic controls were misidentified")
for index, button in ipairs(categoryCards) do
    local edge = assert(adapter.categoryEdges[button])
    assert(textTracked[button] and not buttons[button] and not faded[button.Icon] and not faded[button.Cover]
        and edge.parent == LFGListingFrame.CategoryView and edge.allPoints == button.Icon
        and surfaces[edge].spec.fillVisible == false and surfaces[edge].spec.border == 1,
        "category lost its skinned frame or Blizzard illustration")
    button.OnClick()
    assert(chosen == categoryNames[index] and sounds == index, "category click or sound changed")
end
-- Role buttons: the coloured halo is decoration; the role icon (normal
-- texture) and the not-recommended cover carry meaning. Role checkboxes and
-- the new-player checkbox take the window's checkmark colours.
local listingFrame = _G.LFGListingFrame
local flatIcons = adapter.flatIcons
local expectedAtlas = { TANK = "groupfinder-icon-role-large-tank", HEALER = "groupfinder-icon-role-large-heal",
    DAMAGER = "groupfinder-icon-role-large-dps" }
for _, role in ipairs(listingFrame.SoloRoleButtons.RoleButtons) do
    assert(faded[role.Background] == "blizzardWindows:forever-group-finder", "role halo stayed visible")
    -- The ringed, glowing native icon is replaced by the flat role icon;
    -- the not-recommended cover stays native.
    local icon = flatIcons[role]
    assert(icon and icon.atlas == expectedAtlas[role.roleID] and icon.visible, "role kept its ringed native icon")
    assert(faded[role:GetNormalTexture()] and not faded[role.cover], "role icon or cover handled wrongly")
    assert(checked[role], "role checkbox kept Blizzard's yellow check")
end
assert(faded[listingFrame.GroupRoleButtons.RoleIcon.Background], "group role halo stayed visible")
do
    local icon = assert(flatIcons[grouped])
    assert(icon.atlas == expectedAtlas.TANK)
    grouped.roleID = "HEALER"
    if hooks.LFGListingRoleIcon_UpdateRoleTexture then hooks.LFGListingRoleIcon_UpdateRoleTexture(grouped) end
    assert(flatIcons[grouped] == icon and icon.atlas == expectedAtlas.HEALER, "grouped role stayed Tank after assignment")
end
local newcomerIcon = flatIcons[newPlayerButton]
assert(newcomerIcon and newcomerIcon.atlas == "newplayerchat-chaticon-newcomer" and newcomerIcon.visible
    and faded[newPlayerButton:GetNormalTexture()] and faded[newcomerBadge] and not faded[newcomerIcon],
    "New Player Friendly kept its ringed flag or faded its own icon")
assert(checked[newPlayerButton.CheckButton], "new-player checkbox kept Blizzard's check")
-- The eye gets an owned bezel above it: theme-tinted ring, nothing written to the eye.
local eye = _G.LFGParentFramePortrait
local bezel
for _, frame in ipairs(childFrames) do if frame.parent == eye then bezel = frame end end
assert(bezel and bezel.parent == eye and bezel.level == 13 and bezel.ring.desaturated
    and bezel.ring.anchors[1] == eye and bezel.ring.color[1] == 0.25 and bezel.shown,
    "the Group Finder eye kept its stone ring instead of the owned bezel")
local browse, who = _G.LFGBrowseFrame, _G.LFGWhoListFrame
local bands = adapter.bands
local caption, filters = bands[LFGParentFrame], bands[browse]
assert(caption and caption.TOPLEFT[1] == LFGParentFrame and filters and filters.allPoints == browse.Bg,
    "title and search controls are missing their anchored bands")
local whoHeader = bands[who]
assert(whoHeader and whoHeader.allPoints == who.headerBackground, "Who filters are missing their anchored band")
local browseFooter, listingFooter = bands[browse.GroupInviteButton], bands[listingFrame.PostButton]
assert(browseFooter and browseFooter.TOPLEFT[1] == browse.SendMessageButton and browseFooter.BOTTOMRIGHT[1] == browse.GroupInviteButton
    and listingFooter and listingFooter.TOPLEFT[1] == listingFrame.BackButton and listingFooter.BOTTOMRIGHT[1] == listingFrame.PostButton,
    "action bars do not follow the native buttons")
assert(buttons[browse.GroupInviteButton].role == "buttonPrimary" and buttons[listingFrame.PostButton].role == "buttonPrimary",
    "primary actions are missing their emphasis")
local installedBands = { caption, filters, whoHeader, rolesSection, browseFooter, listingFooter }
for _, band in ipairs(installedBands) do
    assert(surfaces[band].spec.opaqueFill and surfaces[band].spec.border == 1 and surfaces[band].visible,
        "group finder band is missing solid contrast")
end
for label, region in pairs({
    ["listing inset CustomBG"] = listingInset.CustomBG, ["listing inset Border"] = listingInset.Border,
    ["listing divider"] = divider, ["activity BarTop"] = activityView.BarTop,
    ["activity BarMiddle"] = activityView.BarMiddle, ["browse BackgroundArt"] = browse.BackgroundArt,
    ["browse Bg"] = browse.Bg, ["browse BarTop"] = browse.BarTop, ["browse BarMiddle"] = browse.BarMiddle,
    ["browse inset Border"] = browseInset.Border, ["who BackgroundArt"] = who.BackgroundArt,
    ["who headerBackground"] = who.headerBackground, ["who insideFrame"] = who.insideFrame,
    ["who BarTop"] = who.BarTop, ["who BarMiddle"] = who.BarMiddle,
}) do
    assert(faded[region] == "blizzardWindows:forever-group-finder", "70009 group finder art stayed visible: " .. label)
end
assert(buttons[whoFilter] and buttons[whoFilter].role == "button"
    and buttons[whoFilter].regions[1] == "Background" and not faded[whoFilter],
    "the Who filter dropdown must be skinned as a button, not faded")
assert(buttons[who.EditBox] and buttons[who.EditBox].role == "input", "Who search lost its input skin")

-- These exact controls have parentKeys, but the depth-zero panel pass does
-- not visit them. Refresh is recognized by the generic pass; the rest need
-- the Forever adapter. Their semantic Icon regions must remain visible.
for _, control in ipairs({ browse.CategoryDropdown, browse.ActivityDropdown, browse.OptionsButton }) do
    local passive = surfaces[control] and surfaces[control].spec
    assert(not buttons[control] and passive and passive.interactive == false and passive.motion == false,
        "protected browse dropdown entered the general button/menu callback path")
    assert(not faded[control.Icon] and faded[control.Background], "passive skin lost the icon or left native background")
end
for _, control in ipairs({ browse.RefreshButton,
    browse.SendMessageButton, browse.GroupInviteButton, who.WhoSearch,
    _G.LFGListingFrame.BackButton, _G.LFGListingFrame.PostButton,
    _G.LFGListingFrame.GroupRoleButtons.RolePollButton,
    _G.LFGListingFrame.GroupRoleButtons.RoleDropdown, activityView.PlayStyleDropdown, activityView.VoiceChatDropdown }) do
    assert(buttons[control], "Forever browser control stayed unskinned")
    assert(not faded[control.Icon], "a browser action lost its semantic icon")
    assert(faded[control:GetNormalTexture()], "native button chrome covered the browser skin")
end
assert(frames[activityView] and frames[activityView.Comment], "activity controls/comment missed the skin")

-- Mainline LargeSideTabButtonTemplate is a Frame, so ApplyButton cannot
-- decorate it. Keep its icon/mask and take selection from SetChecked.
local browseTab = _G.LFGParentFrame.BrowsingTab
assert(surfaces[browseTab] and surfaces[browseTab].active == true,
    "Forever's Frame-based side tab did not receive its selected surface")
assert(faded[browseTab.Background] and faded[browseTab.SelectedTexture]
    and not faded[browseTab.Icon] and not faded[browseTab.Mask], "side-tab semantic art was changed")
assert(not faded[browseTab.HighlightTexture], "Frame side tab lost native mouseover feedback")
-- The Legacy tab tile: fitted to the icon (the frame keeps the art's right
-- padding), edge above the icon, selection drawn on the edge.
local tabSurface = surfaces[browseTab]
assert(tabSurface.spec.selectionEdge and tabSurface.spec.radius == 6
    and tabSurface.fill.anchors[1] == browseTab.Icon and tabSurface.edge.anchors[2] == browseTab.Icon
    and tabSurface.edge.layer == "OVERLAY", "Forever side tab tile is not fitted to its icon like the Legacy tabs")
browseTab:SetChecked(false)
assert(surfaces[browseTab].active == false, "side tab selection did not follow Blizzard")

local later = { Icon = {}, Cover = {}, Label = {}, HighlightTexture = {} }
_G.LFGListingFrame.CategoryView.CategoryButtons[5] = later
hooks.LFGListingCategorySelection_UpdateCategoryButtons()
local laterEdge = assert(adapter.categoryEdges[later])
assert(textTracked[later] and not buttons[later] and not faded[later.Icon] and not faded[later.Cover],
    "new category card lost the native art or text skinning")
function later:IsShown() return false end
hooks.LFGListingCategorySelection_UpdateCategoryButtons()
assert(not surfaces[laterEdge].visible, "a pooled category kept its frame after hiding")
later.IsShown = nil
local browseRow = { ResultBG = {}, Selected = Texture(), Highlight = {}, Name = {}, PartyIcon = {},
    DataDisplay = { DelistButton = Button(), Enumerate = { Icon1 = {} } } }
local whoRow = { Background = {}, Selected = Texture(), Name = {}, InviteButton = Button(),
    SetSelected = function(self, selected) self.Selected:SetShown(selected) end }
local grouping = { ResultBG = {}, CategoryLabel = {}, ExpandIcon = {}, CollapseIcon = {}, Highlight = {} }
local activityRow = { NameButton = Button(), CheckButton = {}, ExpandOrCollapseButton = {} }
_G.LFGBrowseFrame.ScrollBox:Initialize(browseRow)
_G.LFGWhoListFrame.ScrollBox:Initialize(whoRow)
_G.LFGBrowseFrame.ScrollBox:Initialize(grouping)
activityView.ScrollBox:Initialize(activityRow)
assert(buttons[browseRow] and buttons[whoRow]
    and not faded[browseRow.PartyIcon], "pooled group finder rows lost semantic content")
assert(buttons[grouping] and not faded[grouping.ExpandIcon] and not faded[grouping.CollapseIcon],
    "the Groups header was not skinned or lost its collapse controls")
assert(surfaces[grouping].spec.role == "navigation" and surfaces[browseRow].spec.role == "card"
    and not surfaces[browseRow].spec.listItem and not surfaces[whoRow].spec.listItem
    and surfaces[browseRow].spec.selectionEdge and surfaces[whoRow].spec.selectionEdge,
    "group headings, result backgrounds or selected edges lost their styling")
assert(buttons[browseRow.DataDisplay.DelistButton] and buttons[whoRow.InviteButton],
    "pooled row action buttons missed the skin")
assert(not checked[activityRow] and not checked[activityRow.CheckButton] and not checked[activityRow.ExpandOrCollapseButton]
    and next(activityView.ScrollBox.callbacks) == nil, "skin claims native activity tree inputs")
_G.LFGBrowseSearchEntry_SetSelection(browseRow, true)
assert(hooks.LFGBrowseSearchEntry_SetSelection, "browse selection has no native post-hook")
hooks.LFGBrowseSearchEntry_SetSelection(browseRow, true)
whoRow:SetSelected(true)
assert(surfaces[browseRow].active == true and surfaces[whoRow].active == true,
    "skin hid the native selection without retaining selected state")
whoRow:SetSelected(false)
assert(surfaces[whoRow].active == false, "reused Who row retained stale selection")

-- Browse does not reset Selected when a Button is recycled. The selected
-- element A remains in the model while its old Button displays unselected B.
local selectedElement = browseRow:GetElementData()
browse.ScrollBox:Initialize(browseRow, {})
assert(surfaces[browseRow].active == false and browseRow.Selected:IsShown()
    and browse.selectionBehavior.selections[selectedElement] == true,
    "reused browse row took stale Selected art or changed native selection")
browse.ScrollBox:Initialize(browseRow, selectedElement)
assert(surfaces[browseRow].active == true, "selected browse result lost its selection after scrolling back")

-- Forever 1.60.2 has no global: a row carries its own SetSelection
-- (LFGBrowseSearchEntryMixin), one hook per pooled row.
local methodRow = { ResultBG = {}, Selected = Texture(), Highlight = {}, Name = {}, SetSelection = function(self, selected)
    browse.selectionBehavior.selections[self:GetElementData()] = selected
    self.Selected:SetShown(selected)
end }
browse.ScrollBox:Initialize(methodRow)
methodRow:SetSelection(true)
assert(surfaces[methodRow].active == true, "a 1.60.2 result row did not show the clicked group")
methodRow:SetSelection(false)
assert(surfaces[methodRow].active == false, "a 1.60.2 result row kept the previous group selected")
browse.ScrollBox:Initialize(methodRow, {})
methodRow:SetSelection(true)
assert(surfaces[methodRow].active == true, "a recycled 1.60.2 result row lost its selection")

-- Rows initialized while locked down must receive their skin after combat.
-- Reapplying visits existing registrations too; registering alone cannot
-- recover a visible row which was skipped by OnInitializedFrame.
local combatRow = { ResultBG = {}, Selected = Texture(), Highlight = {}, Name = {} }
local protectedRow = { ResultBG = {}, Selected = Texture(), Highlight = {}, Name = {} }
function protectedRow:IsProtected() return true, false end
browse.ScrollBox.rows = { browseRow, grouping, combatRow, protectedRow }
who.ScrollBox.rows = { whoRow }
inCombat = true
browse.ScrollBox:Initialize(combatRow)
assert(buttons[combatRow] and next(deferred) == nil, "safe combat row waited or scheduled a replay")
browse.ScrollBox:Initialize(protectedRow)
assert(not buttons[protectedRow] and next(deferred), "protected row was painted or never deferred")
inCombat = false
for key, callback in pairs(deferred) do deferred[key] = nil callback() end
assert(buttons[protectedRow], "post-combat replay missed an already visible protected row")
protectedRow.IsProtected = nil
inCombat = true
browseTab:SetChecked(true)
assert(not next(deferred) and surfaces[browseTab].active == true, "safe tab selection waited until combat ended")
inCombat = false
for key, callback in pairs(deferred) do deferred[key] = nil callback() end
assert(surfaces[browseTab].active == true, "post-combat replay missed side-tab selection")
assert(adapter.Disable() and next(frames) == nil)
grouped.roleID = "TANK"
hooks.LFGListingRoleIcon_UpdateRoleTexture(grouped)
assert(flatIcons[grouped].atlas == expectedAtlas.HEALER, "disabled grouped role hook repainted")
for _, icon in pairs(adapter.flatIcons) do assert(icon.visible == false, "disable left a flat role icon visible") end
assert(bezel.shown == false, "disable left the eye bezel visible")
for _, band in ipairs(installedBands) do
    assert(not surfaces[band].visible, "disable left a group finder band visible")
end
assert(next(_G.LFGBrowseFrame.ScrollBox.callbacks) == nil
    and next(_G.LFGWhoListFrame.ScrollBox.callbacks) == nil
    and next(activityView.ScrollBox.callbacks) == nil,
    "group finder row callbacks survived disable")
textTracked[later] = nil
hooks.LFGListingCategorySelection_UpdateCategoryButtons()
assert(not textTracked[later], "disabled skin repainted a card")
local disabledActive = surfaces[browseTab].active
browseTab:SetChecked(false)
assert(surfaces[browseTab].active == disabledActive and surfaces[browseTab].visible == false,
    "disabled side tab repainted or left its surface visible")
local frameCount = #childFrames
assert(adapter.Apply() and #childFrames == frameCount, "re-enable did not reuse the owned frames")
assert(buttons[combatRow] and surfaces[browseTab].visible == true,
    "re-enable did not replay already visible rows/tabs")
for _, band in ipairs(installedBands) do
    assert(surfaces[band].visible, "re-enable failed to reuse the bands")
end
adapter.Disable()
-- Older Forever builds omit the voice selector; the remaining controls still skin.
activityView.VoiceChatDropdown = nil
assert(adapter.Apply() and buttons[activityView.PlayStyleDropdown],
    "an older listing without a voice selector did not skin")
adapter.Disable()

-- A queued apply/repaint must not revive the adapter after disable.
inCombat = true
assert(adapter.Apply() and frames[LFGParentFrame] and next(deferred) == nil,
    "cold unprotected LFG chrome waited until combat ended")
adapter.Disable()
function LFGParentFrame:IsProtected() return true, false end
assert(adapter.Apply() and next(deferred), "combat Apply was not queued")
adapter.Disable()
assert(next(deferred) == nil and not adapter.active, "disable retained queued group finder paint")
LFGParentFrame.IsProtected = nil
inCombat = false

-- SetActiveTab updates the parent after setting the three visibility flags.
-- The activity filters in a native pane can stop before its OnShow post-hook.
do
    local visible, counters = {}, {}
    local original = namespace.GenericWindows.ApplyFrame
    namespace.GenericWindows.ApplyFrame = function(frame, ...)
        counters[frame] = (counters[frame] or 0) + 1
        return original(frame, ...)
    end
    local panes = { LFGListingFrame, LFGBrowseFrame, LFGWhoListFrame }
    function LFGParentFrame:UpdateTabs() end
    local motion = namespace.MenuMotion
    local activated, fades, previousTrack = nil, {}, namespace.GenericWindows.TrackMenuMotion
    namespace.GenericWindows.TrackMenuMotion = function(pane, owner, window, contentOnly)
        assert(owner == adapter.owner and not window and contentOnly, "early tab fade requested a subtree scan")
        fades[pane] = true
    end
    namespace.MenuMotion = { ActivateDeferredPane = function(_, pane) activated = pane end }
    for _, pane in ipairs(panes) do
        function pane:IsVisible() return visible[self] == true end
    end
    local showHooks = {}
    local function NativeShow() end
    for _, pane in ipairs({ browse, who }) do
        function pane:GetScript(event) if event == "OnShow" then return NativeShow end end
        function pane:HookScript(event, handler)
            assert(event == "OnShow" and not showHooks[self], "duplicate finder pane hook")
            showHooks[self] = handler
        end
    end
    local function Reveal(pane, interrupted)
        for id, child in ipairs(panes) do
            visible[child] = child == pane
            if child == pane then LFGParentFrame.selectedTab = id end
        end
        if not interrupted and showHooks[pane] then showHooks[pane](pane) end
    end
    local function Show(pane)
        Reveal(pane)
        LFGParentFrame:UpdateTabs()
    end
    assert(adapter.Apply() and frames[LFGParentFrame])
    assert(not frames[LFGListingFrame] and not frames[LFGBrowseFrame] and not frames[LFGWhoListFrame],
        "hidden group finder panes were painted at load")
    for _, pane in ipairs(panes) do assert(fades[pane], "first opening lost its fade") end
    assert(adapter.Apply())
    -- A visible result pane must not depend on a later parent notification.
    faded[browse.Inset.CustomBG], faded[browse.Bg], buttons[browse.RefreshButton] = nil, nil, nil
    Reveal(browse)
    assert(faded[browse.Inset.CustomBG] and faded[browse.Bg] and buttons[browse.RefreshButton],
        "Browse first show left the native artwork, header and refresh button")
    assert(frames[LFGBrowseFrame] and not frames[LFGListingFrame] and not frames[LFGWhoListFrame],
        "opening Browse painted a sibling or missed its panel")
    for _ = 1, 25 do Show(LFGBrowseFrame) end
    assert(counters[LFGBrowseFrame] == 1, "clean pane reopened through a full paint")
    Show(LFGListingFrame)
    assert(frames[LFGListingFrame] and not frames[LFGWhoListFrame] and activated == LFGListingFrame)
    function LFGWhoListFrame:IsProtected() return true, false end
    inCombat = true
    Reveal(who)
    assert(not frames[LFGWhoListFrame] and next(deferred), "combat protected pane painted or lost its request")
    inCombat = false
    local key, replay = next(deferred)
    deferred[key] = nil
    replay()
    assert(frames[LFGWhoListFrame], "protected pane did not resume")
    LFGWhoListFrame.IsProtected = nil
    adapter.Disable()
    visible = {}
    assert(adapter.Apply())
    faded[who.BackgroundArt], faded[who.headerBackground], buttons[who.EditBox] = nil, nil, nil
    Reveal(who)
    assert(faded[who.BackgroundArt] and faded[who.headerBackground] and buttons[who.EditBox],
        "Who first show left the native artwork, header and search box")
    local whoCount = counters[who]
    -- Native activity filtering can interrupt Browse before its OnShow hook.
    Reveal(browse, true)
    LFGParentFrame:UpdateTabs()
    assert(frames[browse] and counters[browse] == 2, "parent selector missed interrupted Browse show")
    for _ = 1, 25 do
        Show(who)
        Show(browse)
    end
    assert(counters[who] == whoCount and counters[browse] == 2, "tab switches repeated static skin work")
    adapter.Disable()
    visible = {}
    assert(adapter.Apply())
    adapter.Disable()
    Reveal(browse)
    assert(not frames[browse], "disabled finder still painted a shown pane")
    Show(LFGListingFrame)
    assert(not frames[LFGListingFrame], "disabled pane retained deferred paint")
    for _, pane in ipairs(panes) do pane.IsVisible, pane.GetScript, pane.HookScript = nil, nil, nil end
    namespace.MenuMotion = motion
    namespace.GenericWindows.TrackMenuMotion = previousTrack
    namespace.GenericWindows.ApplyFrame = original
end

categoryEnabled = false
assert(adapter.Apply() and not mockEventFrame.events.ADDON_LOADED)

-- Retail has no Blizzard_GroupFinder_VanillaStyle: the client guard is the
-- only one, and it keeps the adapter off.
categoryEnabled = true
namespace.Client.isForever = false
local retailApplied, retailState = adapter.Apply()
assert(retailApplied and retailState == "disabled" and not adapter.active
    and not mockEventFrame.events.ADDON_LOADED, "the Forever group finder skin ran on Retail")

namespace.Client.isForever = true
local shown, selected, sent, locked = true, nil, {}, false
local groups = { [1] = { leaderName = "Example-Realm" }, [2] = { leaderName = "Other-Realm" } }
namespace.SuiteCore = function()
    return {
        Finite = function(value) return type(value) == "number" and value == value and value < math.huge end,
        PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
        ChatLocked = function() return locked end,
        Text = function(text) return text end,
    }
end
namespace.Print = function() end
local inaccessible = { 31 }
canaccesstable = function(ids) return ids ~= inaccessible end
groups[1].activityIDs, groups[2].activityIDs = { 31, 37 }, { 38 }
local category, chosenActivity, searches = 2, nil, 0
C_LFGList = {
    GetSearchResultInfo = function(id) return groups[id] end,
    HasSearchResultInfo = function(id) return groups[id] ~= nil end,
    GetActivityInfoTable = function(id) return { fullName = "Dungeon " .. id, shortName = "D" .. id } end,
}
C_ChatInfo = {
    IsChatLineCensored = function(id) return id == 10 end,
    SendChatMessage = function(text, kind, _, name) sent[#sent + 1] = { text, kind, name } end,
}
GetNormalizedRealmName = function() return "Realm" end
YOU = "You"
LFGVanillaBrowseDividerType = { CategorySolo = 1 }
TreeDataProviderConstants = { IncludeCollapsed = false, SkipInvalidation = true }
ScrollBoxConstants = { AlignNearest = 0, NoScrollInterpolation = true }
local offered = { 31, 32, 33, 34, 35, 36, 37, 38 }
LFGUtil_GetFilteredActivities = function() return offered end
LFGBrowse_DoSearch = function() searches = searches + 1 end
wipe = function(target) for key in pairs(target) do target[key] = nil end end
browse.CategoryDropdown.GetValue = function() return category end
browse.ActivityDropdown.UpdateHeader = function() end
browse.ActivityDropdown.ValueIsSelected = function(_, id) return chosenActivity == id end
browse.ActivityDropdown.ValueToggleSelected = function(self, id)
    if chosenActivity == id then chosenActivity = nil else chosenActivity = id end
    self:UpdateHeader()
end
browse.searching = false
browse.selectionBehavior.GetSelectedElementData = function() return selected and { selected } or {} end
browse.IsVisible = function() return shown end
browse.GetWidth = function() return 458 end
browse.UpdateButtonState = function() end
browse.RefreshDropdowns = function() end
browse.ResetDropdowns = function() category = 0 end
for _, button in ipairs({ browse.SendMessageButton, browse.GroupInviteButton }) do
    button.width = 110
    button.GetWidth = function(self) return self.width end
    button.SetWidth = function(self, width) self.width = width end
end

local paneScripts, boxScripts, timers = {}, {}, {}
browse.HookScript = function(_, event, handler) paneScripts[event] = handler end
local box, right, bottom = browse.ScrollBox, -22, 40
box.HookScript = function(_, event, handler) boxScripts[event] = handler end
box.GetNumPoints = function() return 2 end
box.GetPoint = function(_, index)
    if index == 1 then return "TOPLEFT", browse, "TOPLEFT", 7, -112 end
    return "BOTTOMRIGHT", browse, "BOTTOMRIGHT", right, bottom
end
box.SetPoint = function(self, point, relativeTo, relativePoint, x, y)
    assert(point == "BOTTOMRIGHT" and relativeTo == browse and relativePoint == point and x == right)
    bottom = y
    boxScripts.OnSizeChanged(self)
end
box.ScrollToElementData = function(self, node) self.scrolledTo = node end
C_Timer = { After = function(_, handler) timers[#timers + 1] = handler end }
local function Drain()
    for _ = 1, 8 do
        local timer = table.remove(timers, 1)
        if not timer then return end
        timer()
    end
    error("group finder layout did not settle")
end

local Spawn = CreateFrame
function CreateFrame(kind, ...)
    local frame = Spawn(kind, ...)
    local function Noop() end
    frame.SetHeight, frame.SetSize, frame.SetJustifyH, frame.SetWordWrap = Noop, Noop, Noop, Noop
    frame.SetFontObject, frame.SetFading, frame.SetMaxLines, frame.EnableMouseWheel = Noop, Noop, Noop, Noop
    frame.SetNormalFontObject, frame.SetDisabledFontObject, frame.SetFontString, frame.EnableMouse = Noop, Noop, Noop, Noop
    frame.SetAutoFocus, frame.SetTextInsets, frame.SetMaxBytes, frame.ClearFocus = Noop, Noop, Noop, Noop
    frame.ClearAllPoints, frame.SetWidth = Noop, Noop
    frame.GetWidth = function() return 388 end
    frame.GetParent = function(self) return self.parent end
    frame.SetShown = function(self, on) self.shown = on end
    frame.SetEnabled = function(self, on) self.enabled = on end
    frame.CreateFontString = function() return CreateFrame("FontString") end
    frame.IsVisible = function(self) return shown and self.shown end
    frame.SetText = function(self, text) self.text = text end
    frame.GetText = function(self) return self.text end
    frame.AddMessage = function(self, body) self.line = body end
    frame.Clear = function(self) self.line = nil end
    frame.UnregisterAllEvents = function(self) self.events = {} end
    return frame
end

-- The native view sets height at acquisition and reuses frames for the same node.
local view, visible = {}, {}
box.GetView = function() return view end
view.GetDataProvider = function(self) return self.provider end
view.GetElementExtentCalculator = function(self) return self.extent end
view.SetElementExtentCalculator = function(self, calculator) self.extent = calculator end
view.GetTemplateExtentFromElementData = function(_, node) return node.data.resultID and 52 or 36 end
local function NativeLayout(provider)
    assert(view.provider == provider)
    local order, present = {}, {}
    for _, node in ipairs(provider.nodes) do
        order[#order + 1], present[node] = node, true
        for _, child in ipairs(node.children) do order[#order + 1], present[child] = child, true end
    end
    for node, row in pairs(visible) do
        if not present[node] then box:Emit("released", row, node); visible[node] = nil end
    end
    local y = 0
    box.rows = {}
    for index, node in ipairs(order) do
        local row = visible[node]
        if not row then
            row = CreateFrame("Button")
            row.resultID = node.data.resultID
            row.height = view.extent and view.extent(index, node) or view:GetTemplateExtentFromElementData(node)
            visible[node] = row
            box:Initialize(row, node)
        end
        box.rows[index] = row
        row.top = y
        y = y + row.height
    end
    box:Emit("updated")
end
local function Provider(ids)
    local provider = { nodes = {}, byID = {} }
    function provider:EnumerateEntireRange() return ipairs(self.nodes) end
    function provider:FindElementDataByPredicate(predicate)
        for _, node in ipairs(self.nodes) do if predicate(node) then return node end end
    end
    function provider:Invalidate() if view.provider == self then NativeLayout(self) end end
    for _, id in ipairs(ids) do
        local node = { data = { resultID = id }, children = {} }
        function node:Insert(data)
            local child = { data = data, parent = self }
            table.insert(self.children, child)
            provider:Invalidate()
            return child
        end
        function node:Remove(child, skip)
            for i, current in ipairs(self.children) do
                if current == child then table.remove(self.children, i) break end
            end
            if not skip then provider:Invalidate() end
        end
        provider.nodes[#provider.nodes + 1], provider.byID[id] = node, node
    end
    return provider
end
local provider = Provider({ 1, 2 })
view.provider = provider
NativeLayout(provider)
local function SelectResult(id)
    selected = id and provider.byID[id] or nil
    browse:UpdateButtonState()
    Drain()
end

assert(adapter.Apply())
Drain()
local state = assert(namespace.ForeverGroupFinderBrowse.state)
assert(bottom == 55 and browse.SendMessageButton.width == 205 and browse.GroupInviteButton.width == 205,
    "the list and equal footer actions did not fit")
assert(state.rail.buttons[1].text == "D31" and state.rail.next.enabled, "the dungeon strip did not populate")
state.rail.next.scripts.OnClick()
assert(state.rail.buttons[1].text == "D37" and not state.rail.next.enabled, "paging missed later dungeons")
state.rail.buttons[1].scripts.OnClick(state.rail.buttons[1])
Drain()
assert(not chosenActivity and searches == 0, "shortcut changed Blizzard selection or called protected search")
local rail = state.rail
assert(not hooks[browse.ActivityDropdown] and not hooks[browse.CategoryDropdown], "native search menus were hooked")
assert(surfaces[rail.buttons[1]].active and #rail.matches == 1 and rail.matches[1] == provider.byID[1],
    "shortcut missed a listing with multiple dungeon IDs")
rail.buttons[2].scripts.OnClick(rail.buttons[2])
assert(#rail.matches == 2, "multiple local dungeon filters should include either activity")
box.ScrollToElementData = function(self, node)
    assert(not rail.results.panel:IsShown(), "navigation began while local matches were still active")
    self.scrolledTo = node
end
rail.results.rows[2].scripts.OnClick(rail.results.rows[2])
assert(box.scrolledTo == provider.byID[2] and not rail.results.panel:IsShown(), "result did not return to native list")
browse.searching = true
rail.buttons[1].scripts.OnClick(rail.buttons[1])
assert(not rail.results.panel:IsShown(), "shortcut ran during a native search")
browse.searching = false
rail.buttons[1].scripts.OnClick(rail.buttons[1])
category = 1
browse:UpdateButtonState()
Drain()
assert(not rail.frame:IsShown() and not next(rail.filters) and not rail.results.panel:IsShown(),
    "native category change kept stale local results")
category = 2
browse:UpdateButtonState()
Drain()
assert(rail.frame:IsShown() and searches == 0 and not chosenActivity, "native category search was reentered")

-- "Ignore suggested level" (Blizzard's ActivityFiltersChanged) changes the offered dungeons and only resets the
-- category; picking Dungeons again must show the new ones, also when both happen before the queued refresh.
local everyLevel = offered
offered = { 31, 32 }
browse:ResetDropdowns()
Drain()
assert(not rail.frame:IsShown(), "the strip kept its dead shortcuts after Blizzard reset the category")
category = 2
browse:UpdateButtonState()
Drain()
assert(rail.frame:IsShown() and rail.buttons[2]:IsShown() and not rail.buttons[3]:IsShown(),
    "the strip kept the old level range")
offered = everyLevel
browse:ResetDropdowns()
category = 2
browse:UpdateButtonState()
Drain()
assert(rail.buttons[3]:IsShown() and rail.next.enabled, "the strip missed the dungeons of the wider level range")

LFG_LIST_NO_RESULTS_FOUND = "No results"
rail.previous.scripts.OnClick()
rail.buttons[2].scripts.OnClick(rail.buttons[2])
assert(rail.results.title.text == LFG_LIST_NO_RESULTS_FOUND and not rail.results.rows[1]:IsShown(),
    "no matching dungeons showed stale listings")
rail.results.close.scripts.OnClick()
local original = provider
for id = 3, 9 do groups[id] = { activityIDs = { 31 }, leaderName = "Member" .. id } end
groups[9].isDelisted = true
groups[10] = { activityIDs = inaccessible }
view.provider = Provider({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
rail.buttons[1].scripts.OnClick(rail.buttons[1])
assert(#rail.matches == 7 and rail.results.next.enabled, "pagination included a delisted or inaccessible group")
locked = true
rail.results.next.scripts.OnClick()
assert(rail.results.first == 1, "restricted chat exposed a second page")
locked = false
rail.results.next.scripts.OnClick()
assert(rail.results.rows[1].text == "Member8" and not rail.results.rows[2]:IsShown(), "page rollover kept old rows")
view.provider = original
box.scrolledTo = nil
rail.results.rows[1].scripts.OnClick()
assert(not box.scrolledTo and not rail.results.panel:IsShown(), "stale search provider scrolled a recycled result")
rail.buttons[1].scripts.OnClick(rail.buttons[1])
browse.searching = true
browse:UpdateButtonState()
Drain()
assert(not rail.results.panel:IsShown() and not next(rail.filters), "search restart kept a stale results popup")
browse.searching = false
assert(not chosenActivity and searches == 0, "local filtering reached native search")
assert(not box.callbacks.updated, "idle browser installed a per-scroll whisper check")
SelectResult(1)
local first = assert(state.contacts["example-realm"])
assert(first.node.parent == provider.byID[1] and first.widgets.panel:GetParent() == visible[first.node],
    "the whisper is not attached to its own result")
assert(visible[first.node].height == 144 and visible[provider.byID[2]].top == 196 and bottom == 55,
    "the inline conversation did not push the next row down inside the viewport")
assert(box.scrolledTo == first.node, "the opened conversation was not brought into view")
first.widgets.input:SetText("  still assembling?  ")
locked = true
first.widgets.input.scripts.OnEnterPressed()
assert(#sent == 0 and first.widgets.input:GetText() ~= "", "locked chat sent or lost its draft")
locked = false
SelectResult(2)
local second = assert(state.contacts["other-realm"])
assert(visible[first.node].height == 24 and not first.widgets.body:IsShown() and second.widgets.body:IsShown(),
    "opening a second conversation did not collapse the first in place")
first.widgets.send.scripts.OnClick()
assert(#sent == 0, "a collapsed draft could send to the wrong listing")
first.widgets.header.scripts.OnClick()
assert(state.expanded == first and visible[first.node].height == 144 and visible[second.node].height == 24,
    "the inline header did not reopen its own conversation")
first.widgets.send.scripts.OnClick()
assert(#sent == 1 and sent[1][1] == "still assembling?" and sent[1][2] == "WHISPER" and sent[1][3] == "Example-Realm",
    "reopening a thread lost its draft or sent to the highlighted listing instead")
do
    -- Blizzard_LFGVanilla_Browse.lua:534,580. A retained row can move under the
    -- mouse without running the native initializer again. Only Update checks nil.
    local row, other = visible[provider.byID[1]], visible[provider.byID[2]]
    local function Hover(entry)
        if entry:IsShown() then
            local searchResultInfo = C_LFGList.GetSearchResultInfo(entry.resultID)
            return searchResultInfo.numMembers
        end
    end
    local function NativeUpdate(entry)
        assert(entry:IsShown() and not groups[entry.resultID], "a live or already hidden result was repainted")
        entry:Hide()
    end
    local listing = groups[1]
    groups[2].numMembers = 3
    LFGBrowseSearchEntry_Update = NativeUpdate
    groups[1] = nil
    inCombat = true
    box:Emit("updated")
    assert(not row:IsShown(), "an unprotected row could still trigger a stale tooltip during combat")
    row:Show()
    row.IsProtected = function() return true, false end
    box:Emit("updated")
    assert(row:IsShown(), "an implicitly protected row was changed during combat")
    inCombat = false
    assert(state.listener.events.PLAYER_REGEN_ENABLED, "no retry for combat-protected rows")
    state.listener.scripts.OnEvent(state.listener, "PLAYER_REGEN_ENABLED")
    assert(not row:IsShown(), "a missed update remained hoverable after combat")
    row.IsProtected = nil
    row:Show()
    locked = true
    box:Emit("updated")
    locked, shown = false, false
    box:Emit("updated")
    shown = true
    assert(row:IsShown(), "an unavailable browser mutated a native row")
    NativeLayout(provider)
    assert(not Hover(row) and not row:IsShown() and Hover(other) == 3, "stale hover after scrolling an inline whisper")
    assert(state.expanded == first and first.widgets.panel:IsVisible(), "expired listing closed the conversation")
    box:Emit("updated")
    row:Show()
    first.widgets.input:SetText("still here")
    first.widgets.input.scripts.OnEnterPressed()
    assert(not Hover(row) and not row:IsShown() and sent[#sent][1] == "still here" and sent[#sent][3] == first.name,
        "sending with a vanished listing exposed a dead row or lost the original recipient")
    -- 1.60.2 has the same nil-unsafe tooltip, but Update lives on the row.
    LFGBrowseSearchEntry_Update, row.Update = nil, NativeUpdate
    row:Show()
    assert(state.listener.events.LFG_LIST_UPDATE_SEARCH_RESULTS, "missing result-cache change listener")
    state.listener.scripts.OnEvent(state.listener, "LFG_LIST_UPDATE_SEARCH_RESULTS")
    assert(not Hover(row) and not row:IsShown() and Hover(other) == 3, "expired result survived a cache update")
    groups[1], row.Update = listing, nil
    row:Show()
    local otherListing = groups[2]
    groups[2], other.Update = nil, NativeUpdate
    state.listener.scripts.OnEvent(state.listener, "CHAT_MSG_WHISPER_INFORM", "sent", first.name,
        nil, nil, nil, nil, nil, nil, nil, nil, 9)
    assert(not Hover(other) and not other:IsShown() and row:IsShown(), "a neighbouring result expired while whispering")
    first.widgets.history:Clear()
    groups[2], other.Update = otherListing, nil
    other:Show()
end
do
    local history, wheel, offset, maximum = first.widgets.history, {}, 0, 0
    function box:OnMouseWheel(delta) wheel[#wheel + 1] = delta end
    function history:AtTop() return offset == maximum end
    function history:AtBottom() return offset == 0 end
    function history:ScrollUp() offset = math.min(maximum, offset + 1) end
    function history:ScrollDown() offset = math.max(0, offset - 1) end
    local function Turn(delta) history.scripts.OnMouseWheel(history, delta) end
    Turn(-1)
    Turn(1)
    assert(#wheel == 2 and wheel[1] == -1 and wheel[2] == 1, "an empty whisper trapped the dungeon browser wheel")
    maximum = 1
    Turn(1)
    assert(offset == 1 and #wheel == 2, "scrolling chat also moved the result list")
    Turn(1)
    Turn(-1)
    assert(offset == 0 and #wheel == 3 and wheel[3] == 1, "history did not hand off at the top")
    Turn(-1)
    assert(#wheel == 4 and wheel[4] == -1, "history did not hand off at the bottom")
end
-- The listing goes away without a new search (taken down, or the player joined): the open
-- conversation still shows the leader's lines, so its reply must reach the named leader too.
for _, field in ipairs({ "isDelisted", "hasSelf" }) do
    groups[1][field], selected = true, nil
    browse:UpdateButtonState()
    Drain()
    local before = #sent
    first.widgets.input:SetText("on my way")
    first.widgets.input.scripts.OnEnterPressed()
    assert(#sent == before + 1 and sent[#sent][1] == "on my way" and sent[#sent][3] == "Example-Realm"
        and first.widgets.input:GetText() == "", field .. ": a reply in the open conversation was silently not sent")
    groups[1][field] = nil
end
local function Receive(name, lineID)
    state.listener.scripts.OnEvent(state.listener, "CHAT_MSG_WHISPER", "hello", name,
        nil, nil, nil, nil, nil, nil, nil, nil, lineID)
end
Receive("Example", 10)
Receive("Unrelated-Realm", 11)
assert(not first.widgets.history.line and not second.widgets.history.line, "censored or unrelated chat entered a thread")
Receive("Other", 12)
assert(not first.widgets.history.line and second.widgets.history.line == "Other: hello", "a reply missed its collapsed thread")

first.widgets.input:SetText("survive")
browse.searching, view.provider, selected = true, nil, nil
browse:UpdateButtonState()
Drain()
assert(state.contacts["example-realm"] == first and not first.node, "temporary search discarded a draft")
browse.searching = false
provider = Provider({ 2, 1 })
view.provider, selected = provider, nil
NativeLayout(provider)
box:Emit("reassigned")
Drain()
assert(first.node.parent == provider.byID[1] and second.node.parent == provider.byID[2], "list refresh detached the conversations")
assert(first.widgets.input:GetText() == "survive", "draft did not survive reordering")
second.widgets.close.scripts.OnClick()
assert(not state.contacts["other-realm"] and #provider.byID[2].children == 0, "closing a thread left a spacer behind")
do
    local widgets = first.widgets
    for id = 20, 32 do
        groups[id] = { leaderName = "User" .. id .. "-Realm", activityIDs = { 31 } }
        provider = Provider({ id })
        view.provider, selected = provider, nil
        NativeLayout(provider)
        box:Emit("reassigned")
        Drain()
        assert(not next(state.contacts) and not state.expanded and not view.extent and not next(state.listener.events),
            "completed search retained an absent leader and whisper listener")
        SelectResult(id)
        assert(state.expanded.widgets == widgets and widgets.input:GetText() == "" and not widgets.history.line,
            "disjoint listings grew the pool or inherited a draft")
    end
    browse.searching, view.provider, selected = true, nil, nil
    browse:UpdateButtonState()
    Drain()
    browse.searching, browse.totalResults = false, 0
    browse:UpdateButtonState()
    Drain()
    assert(not next(state.contacts) and not view.extent and not next(state.listener.events), "completed empty search kept a contact")
    provider = Provider({ 1, 2 })
    view.provider = provider
    NativeLayout(provider)
    SelectResult(1)
end
right, bottom = -6, 40
boxScripts.OnSizeChanged(box)
Drain()
assert(right == -6 and bottom == 55, "scrollbar visibility overwrote the footer inset")
assert(not state.listener.events.CVAR_UPDATE, "legacy whispers registered a masking listener")
assert(adapter.Disable() and bottom == 40 and right == -6 and browse.SendMessageButton.width == 110,
    "disabling the skin did not restore native scrolling and footer geometry")
assert(not view.extent and not next(state.contacts) and not next(state.listener.events) and not box.callbacks.updated
    and #provider.byID[1].children == 0,
    "disabling left threads, their extents, or chat subscriptions behind")

-- Older Forever has no masking API. Reopen with the newer client's display policy.
do
    local masked, player, calls = true, "player", 0
    UnitGUID = function() return player end
    ChatFrameUtil = {
        IsMaskingEnabled = function(key) assert(key == "whisperMessageMasking") return masked end,
        GetMaskedMessageDisplayText = function(kind, text, guid, chatFrame)
            calls = calls + 1
            assert(kind == "WHISPER" and not chatFrame, "the inline panel used a native chat window exemption")
            assert(not guid or type(guid) == "string" and type(player) == "string", "a restricted GUID reached the formatter")
            if text == "unreadable" then return inaccessible end
            return masked and guid ~= player and text:gsub(".", "*") or text
        end,
    }
    assert(adapter.Apply())
    SelectResult(1)
    SelectResult(2)
    local a, b = state.contacts["example-realm"].widgets, state.contacts["other-realm"].widgets
    local listener = state.listener
    local function Deliver(event, text, id, guid)
        listener.scripts.OnEvent(listener, event, text, "Other", nil, nil, nil, nil, nil, nil, nil, nil, id, guid)
    end
    local function Toggle(key, enabled)
        assert(listener.events.CVAR_UPDATE, "open inline chat missed masking changes")
        masked = enabled
        listener.scripts.OnEvent(listener, "CVAR_UPDATE", key, enabled and "1" or "0")
    end
    Deliver("CHAT_MSG_WHISPER", "hi|x", 12, "peer")
    assert(b.history.line == "Other: ****", "an incoming whisper bypassed masking before pipe escaping")
    Deliver("CHAT_MSG_WHISPER", "censored", 10, "peer")
    Receive("Unrelated", 11)
    Deliver("CHAT_MSG_WHISPER_INFORM", "my|reply", 13, "peer")
    assert(calls == 1 and b.history.line == "You: my||reply", "censored, unrelated or outgoing text reached masking")
    Deliver("CHAT_MSG_WHISPER", "self", 14, player)
    assert(b.history.line == "Other: self", "the native self-whisper exemption was lost")
    Deliver("CHAT_MSG_WHISPER", "peer", 15, inaccessible)
    assert(b.history.line == "Other: ****", "a restricted sender disabled masking")
    player = inaccessible
    Deliver("CHAT_MSG_WHISPER", "hello", 16, "peer")
    assert(b.history.line == "Other: *****", "a restricted player GUID disabled masking")
    player = "player"
    Deliver("CHAT_MSG_WHISPER", "unreadable", 17, "peer")
    assert(b.history.line == "Other: *****", "an unreadable display result exposed the raw body")
    b.input:SetText("draft")
    for _, key in ipairs({ "streamerMode", "STREAMERNAMEMASKING", "whisperMessageMasking" }) do
        Toggle(key, false)
        Receive("Example", 18)
        Receive("Other", 19)
        Toggle(key, false)
        Toggle("Sound_EnableSFX", false)
        assert(a.history.line == "Example: hello" and b.history.line == "Other: hello", "an unrelated setting lost chat")
        Toggle(key, true)
        assert(not a.history.line and not b.history.line, "masking left plaintext in an expanded or collapsed thread")
        assert(b.input:GetText() == "draft" and state.expanded.widgets == b, "masking discarded the draft or selection")
    end
    a.close.scripts.OnClick()
    local departing = visible[provider.byID[2]]
    groups[2], departing.Update = nil, function(self) self:Hide() end
    b.close.scripts.OnClick()
    assert(not departing:IsShown(), "closing the last whisper moved a stale row under the pointer")
    assert(not next(listener.events) and not box.callbacks.updated, "closing the last thread left a listener")
    -- SL6-4: Activity rail tooltip clears when the button hides or is emptied, and preserves foreign tooltips.
    local savedTip = GameTooltip
    local tipOwner, tipShown = nil, false
    GameTooltip = {
        SetOwner = function(_, target) tipOwner = target end,
        IsOwned = function(_, target) return tipOwner == target end,
        SetText = function() end,
        Show = function() tipShown = true end,
        Hide = function() tipShown = false; tipOwner = nil end,
    }
    local shortcut = assert(state.rail and state.rail.buttons[1])
    shortcut.scripts.OnEnter(shortcut)
    assert(tipShown and GameTooltip:IsOwned(shortcut), "activity shortcut did not own tooltip")
    assert(shortcut.scripts.OnHide, "activity shortcut missing OnHide tooltip cleanup")
    shortcut:Hide()
    shortcut.scripts.OnHide(shortcut)
    assert(not tipShown and not GameTooltip:IsOwned(shortcut), "hidden activity shortcut retained its own tooltip")
    local foreign = {}
    GameTooltip:SetOwner(foreign); GameTooltip:Show()
    shortcut.scripts.OnLeave(shortcut)
    assert(tipShown and GameTooltip:IsOwned(foreign), "activity shortcut OnLeave hid a foreign tooltip")
    shortcut.scripts.OnHide(shortcut)
    assert(tipShown and GameTooltip:IsOwned(foreign), "activity shortcut OnHide hid a foreign tooltip")
    GameTooltip = savedTip
    adapter.Disable()
end
print("Forever group finder cards, inline whispers, and dungeon shortcuts passed")
