local _, NS = ...

-- Camelot loads Blizzard_GroupFinder_VanillaStyle on demand. Its LFGParentFrame
-- is a different window from Retail's PVEFrame. Keep Blizzard's role icons,
-- category IDs, result rows, scripts, and secure listing controls intact.
-- Mainline templates and native selection lifecycle checked against
-- Gethe/wow-ui-source forever d3c9f5a2, Blizzard_LFGVanilla_ParentFrame.lua.
local OWNER = "blizzardWindows:forever-group-finder"
local ForeverGroupFinder = { active = false, owner = OWNER }
NS.ForeverGroupFinder = ForeverGroupFinder
local Safety = NS.Safety

-- The listing tree and its scrollbar are owned by Blizzard, including all
-- disclosure layout, recycling, scrolling, and selection.
function ForeverGroupFinder.IsActivityList(target)
    if not NS.Client.isForever or not Safety.Public(target) or target == nil then return false end
    local listing = Safety.Field(_G, "LFGListingFrame")
    if not Safety.Public(listing) then return false end
    local activity = Safety.Field(listing, "ActivityView")
    if not Safety.Public(activity) then return false end
    local box, bar = Safety.Field(activity, "ScrollBox"), Safety.Field(activity, "ScrollBar")
    return Safety.Public(box) and target == box or Safety.Public(bar) and target == bar
end

if not NS.Client.isForever then
    function ForeverGroupFinder.Apply() return true, "disabled" end
    ForeverGroupFinder.Disable = ForeverGroupFinder.Apply
    return ForeverGroupFinder
end
ForeverGroupFinder.hooks = {}
ForeverGroupFinder.scrollBoxes = setmetatable({}, { __mode = "k" })
ForeverGroupFinder.surfaces = setmetatable({}, { __mode = "k" })
ForeverGroupFinder.bands = setmetatable({}, { __mode = "k" })
ForeverGroupFinder.categoryEdges = setmetatable({}, { __mode = "k" })
ForeverGroupFinder.selectionHooks = setmetatable({}, { __mode = "k" })
ForeverGroupFinder.rows = setmetatable({}, { __mode = "k" })

local Kit = NS.AdapterKit
local Browse = NS.ForeverGroupFinderBrowse

local ADDON = "Blizzard_GroupFinder_VanillaStyle"
local ROOT_MODE = {
    role = "shell", maxDepth = 0, maxNodes = 1,
    childSurfaces = false, registerDynamicRows = false,
    allowImplicitProtected = true,
}
local PANEL_MODE = {
    role = "panel", maxDepth = 0, maxNodes = 1,
    fillVisible = false, childSurfaces = false, registerDynamicRows = false,
    allowImplicitProtected = true,
}
local TAB_SPEC = {
    role = "navigation", activeRole = "navigationActive", radius = 4,
    inset = 0, allowImplicitProtected = true,
}
local BAND_SPEC = {
    role = "navigation", radius = 4, border = 1, opaqueFill = true, motion = false,
}
local CATEGORY_SPEC = {
    role = "card", radius = 4, border = 1, fillVisible = false, motion = false,
}
local RESULT_SPEC = {
    role = "card", activeRole = "navigationActive", radius = 4,
    inset = 1, border = 0, selectionEdge = true, useControlShape = false, allowImplicitProtected = true,
    regions = { "ResultBG", "Selected", "Highlight" },
}
local RESULT_HEADER_SPEC = {
    role = "navigation", radius = 4, inset = 1, border = 0,
    useControlShape = false, allowImplicitProtected = true,
    regions = { "ResultBG", "Highlight" },
}
local WHO_SPEC = {
    role = "card", activeRole = "navigationActive", radius = 4,
    inset = 1, border = 0, selectionEdge = true, useControlShape = false, allowImplicitProtected = true,
    regions = { "Background", "Selected" },
}
local FILTER_SPEC = {
    role = "button", radius = 4, inset = 1, pillHeight = 20, allowImplicitProtected = true,
    regions = { "Background" },
}
local SEARCH_SPEC = { role = "input", radius = 4, inset = 1, allowImplicitProtected = true }
local BUTTON_SPEC = {
    role = "button", radius = 4, inset = 1, allowImplicitProtected = true,
}
local PRIMARY_SPEC = {
    role = "buttonPrimary", radius = 4, inset = 1, allowImplicitProtected = true,
}
-- LargeSideTabButtonTemplate is a Frame, not a Button. It has no native
-- state-texture setters, so use the surface renderer for the background and
-- selection. Its native HIGHLIGHT layer retains mouseover (Surface's automatic
-- hover overlay applies only to Buttons).
-- Same tab treatment as the Legacy window: a framed tile fitted to the icon
-- (Kit.FitSideTab), with the selection drawn on its edge.
local SIDE_TAB_SPEC = {
    role = "navigation", activeRole = "navigationActive", radius = 6,
    inset = 1, selectionEdge = true, allowImplicitProtected = true,
}
local CONTENT_MODE = {
    rootSurface = false, maxDepth = 0, maxNodes = 1,
    childSurfaces = false, registerDynamicRows = false,
    allowImplicitProtected = true,
}
local INPUT_MODE = {
    role = "input", radius = 4, maxDepth = 0, maxNodes = 1,
    childSurfaces = false, registerDynamicRows = false,
    allowImplicitProtected = true,
}
-- A category pick rebuilds both menus before the protected search. Keep
-- their native state, menu descriptions, callbacks and input scripts intact.
local BROWSE_FILTERS = { "CategoryDropdown", "ActivityDropdown", "OptionsButton" }
local BROWSE_FILTER_SPEC = {
    role = "button", radius = 4, inset = 1, interactive = false, motion = false,
}
-- The role strip's background has no parentKey, so it is found by its atlas.
local ROLE_BACKGROUND_ATLAS = "groupfinder-roles-background"
local PORTRAIT_BACKGROUND_PATH = "interface\\framegeneral\\ui-background-rock"
local PANEL_TABS = { "Tab1", "Tab2", "Tab3" }
local MODE_TABS = { "ListingTab", "BrowsingTab", "WhoListingTab" }
local SkinLoadedWindow

local function RequestRefresh()
    if not ForeverGroupFinder.active then return end
    NS.CombatGate.RunOrDefer(OWNER .. ":refresh", SkinLoadedWindow)
end

-- Apply activates the adapter on Forever only.
local function Enabled()
    return ForeverGroupFinder.active and NS.GenericWindows.IsCategoryEnabled("group")
end

local function CanPaintTarget(target)
    local combat = NS.IsCombatLocked()
    if Safety.CanCreateRegions(target, not combat) then return true end
    if combat then
        local protected, explicit = Safety.GetProtection(target)
        if protected and not explicit then RequestRefresh() end
    end
    return false
end

local function Fade(region)
    if region and CanPaintTarget(region) then
        NS.Cosmetics.Fade(region, OWNER)
    end
end

-- Forever 1.60.1.70009 rebuilt the insets: LFGListingInsetTemplate and the
-- browse inset carry CustomBG plus a common-insideframe Border instead of
-- InsetFrameTemplate's Bg and NineSlice. Both shapes are faded.
local function FadeInset(inset)
    if not inset then return end
    Fade(inset.CustomBG)
    Fade(inset.Bg)
    Fade(inset.Border)
    NS.Cosmetics.FadeNineSlice(inset.NineSlice, OWNER, CanPaintTarget)
end

-- Stone header and the two scroll lines above a result list.
local function FadeListChrome(frame)
    if not frame then return end
    Fade(frame.Bg)
    Fade(frame.BarTop)
    Fade(frame.BarMiddle)
end

local function FadeRoleRegions(...)
    for index = 1, select("#", ...) do
        local region = select(index, ...)
        if Safety.Read(region, "GetAtlas") == ROLE_BACKGROUND_ATLAS then
            Fade(region)
        end
    end
end

local function FadeRoleBackground(roles)
    FadeRoleRegions(Safety.Call(roles, "GetRegions"))
end

local function SkinCategoryEdge(view, button)
    local edge = ForeverGroupFinder.categoryEdges[button]
    if Safety.Read(button, "IsShown") == false then
        if edge then NS.Surface.SetVisible(edge, false) end
        return
    end
    local icon = Kit.Path(button, "Icon")
    if not icon or not CanPaintTarget(button) then return end
    if not edge then
        -- Native ResizeLayoutFrame measures the card's regions and children.
        edge = Safety.CreateChildFrame("Frame", view)
        edge:SetAllPoints(icon)
        local level = Safety.Read(button, "GetFrameLevel")
        if type(level) == "number" then edge:SetFrameLevel(level + 1) end
        ForeverGroupFinder.categoryEdges[button] = edge
    end
    Kit.Ensure(ForeverGroupFinder, edge, CATEGORY_SPEC)
    NS.BlizzardYellow.TrackFrame(button)
end

-- Resolve the native objects on each load or selection. No pane identity
-- is retained across the load-on-demand boundary.
local function CurrentPanes()
    local listing = _G.LFGListingFrame
    local browse = _G.LFGBrowseFrame
    local who = _G.LFGWhoListFrame
    return listing, browse, who
end

local function SkinCategoryCards()
    if not Enabled() then return end
    local listing = CurrentPanes()
    if not Safety.Public(listing) then return end
    local view = listing and listing.CategoryView
    local buttons = view and view.CategoryButtons
    if not buttons or not CanPaintTarget(view) then return end
    for index = 1, #buttons do
        SkinCategoryEdge(view, buttons[index])
    end
end

local function SkinButton(button, spec)
    if not button or not CanPaintTarget(button) then return end
    -- These verified controls carry their semantic icon separately (Icon).
    -- ControlSkin replaces hover/pressed/disabled art, but not normal art.
    local normal = Safety.Call(button, "GetNormalTexture")
    if NS.ControlSkin.ApplyButton(button, OWNER, spec or BUTTON_SPEC) then Fade(normal) end
end

local function SyncSelection(frame, region, selectionBehavior)
    -- Browse's pool reset only hides the parent: Selected can still describe
    -- the previous result. The native model is keyed by current elementData.
    local selected = Safety.Read(selectionBehavior, "IsSelected", frame)
    if type(selected) ~= "boolean" then selected = Safety.Read(region, "IsShown") == true end
    NS.Surface.SetActive(frame, selected)
end

local function OnSelectionChanged(frame)
    if not ForeverGroupFinder.rows[frame] and not ForeverGroupFinder.surfaces[frame] then return end
    if not Enabled() or not CanPaintTarget(frame) then return end
    SyncSelection(frame, frame.Selected or frame.SelectedTexture, ForeverGroupFinder.rows[frame])
end

local function HookSelection(frame, method)
    if ForeverGroupFinder.selectionHooks[frame] then return end
    if Kit.HookFunction(frame, method, Safety.Isolated(OnSelectionChanged)) then
        ForeverGroupFinder.selectionHooks[frame] = true
    end
end

-- A post-hook on Blizzard's global: the card pass is its own error boundary,
-- so a raising pass never reaches Blizzard's caller.
local function OnCategoryButtonsUpdated()
    Safety.Dispatch(SkinCategoryCards)
end

local function SkinResultRow(row, kind, selectionBehavior)
    if not Enabled() or not row or not CanPaintTarget(row) then return end
    if kind == "browse" and Browse.IsInlineElement(row) then return end
    if kind == "browse" and row.ResultBG and (row.Name or row.CategoryLabel) then
        NS.ControlSkin.ApplyButton(row, OWNER, row.CategoryLabel and RESULT_HEADER_SPEC or RESULT_SPEC)
        SkinButton(Kit.Path(row, "DataDisplay", "DelistButton"))
        -- Forever 1.60.2 selects through the row, 1.60.1 through the global of InstallHooks.
        HookSelection(row, "SetSelection")
    elseif kind == "who" and row.Background and row.Name then
        NS.ControlSkin.ApplyButton(row, OWNER, WHO_SPEC)
        SkinButton(row.InviteButton)
        HookSelection(row, "SetSelected")
    else
        return
    end
    ForeverGroupFinder.rows[row] = selectionBehavior or true
    SyncSelection(row, row.Selected, selectionBehavior)
end

-- One registration per list, built once: CallbackRegistry passes it first.
local function OnRowInitialized(registration, row)
    SkinResultRow(row, registration.kind, registration.selectionBehavior)
end

local function RegisterRows(scrollBox, kind, selectionBehavior)
    if not scrollBox then return end
    local registration = ForeverGroupFinder.scrollBoxes[scrollBox]
    if not registration then
        registration = { kind = kind }
        registration.visit = function(row)
            SkinResultRow(row, registration.kind, registration.selectionBehavior)
        end
        registration.event = Kit.RegisterRowCallback(scrollBox, Safety.Isolated(OnRowInitialized), registration)
        if not registration.event then return end
        ForeverGroupFinder.scrollBoxes[scrollBox] = registration
    end
    registration.selectionBehavior = selectionBehavior
    -- ForEachRow waits for the list view Blizzard builds on initialization.
    Kit.ForEachRow(scrollBox, registration.visit)
end

local function SkinFrame(frame, mode)
    if frame and CanPaintTarget(frame) then
        NS.GenericWindows.ApplyFrame(frame, OWNER, mode, true)
    end
end

local function FadePortraitBackground(region, expectedName)
    if Safety.Read(region, "GetName") == expectedName then
        Fade(region)
        return
    end
    local path = Safety.Read(region, "GetTextureFilePath") or Safety.Read(region, "GetTexture")
    if type(path) == "string" and path:lower():gsub("/", "\\") == PORTRAIT_BACKGROUND_PATH then
        Fade(region)
    end
end

local function SkinPortraitPanel(frame)
    if not frame then return end
    SkinFrame(frame, PANEL_MODE)
    -- Browse redeclares $parentBg/Bg for its stone header. The inherited
    -- PortraitFrame background may remain a direct region after its member
    -- is displaced, above the shell's BACKGROUND -7 fill. Match only this
    -- source-verified name/file, including inherited regions without a key.
    local name = Safety.Read(frame, "GetName")
    Kit.ForEachRegion(frame, FadePortraitBackground, type(name) == "string" and name .. "Bg" or false)
end

local function SkinBand(frame, anchor, rightButton)
    if not CanPaintTarget(frame) then return end
    local key = rightButton or frame
    local band = ForeverGroupFinder.bands[key]
    if not band then
        band = Safety.CreateChildFrame("Frame", frame)
        -- Place the opaque strip behind the native controls in this pane.
        local level = Safety.Read(frame, "GetFrameLevel")
        if type(level) == "number" then band:SetFrameLevel(level) end
        if rightButton then
            band:SetPoint("TOPLEFT", anchor, "TOPLEFT", -7, 5)
            band:SetPoint("BOTTOMRIGHT", rightButton, "BOTTOMRIGHT", 7, -5)
        elseif anchor then
            band:SetAllPoints(anchor)
        else
            band:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -2)
            band:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -3, -24)
        end
        ForeverGroupFinder.bands[key] = band
    end
    Kit.Ensure(ForeverGroupFinder, band, BAND_SPEC)
end

-- Role buttons. Forever's UI-LFG-RoleIcon-* atlases bake a bronze ring and
-- a coloured glow into the icon itself, so fading the halo (Background)
-- alone changes little. The native icon is faded and an owned texture shows
-- Blizzard's flat Group Finder role icon (the one its browse rows use). The
-- not-recommended cover (OVERLAY) and the checkbox stay native above it; the
-- checkbox takes the window's checkmark colours. New Player Friendly shows
-- its flag in the same ringed art: the owned icon is Blizzard's newcomer
-- symbol, which its corner badge already uses.
local ROLE_ATLASES = {
    TANK = "groupfinder-icon-role-large-tank",
    HEALER = "groupfinder-icon-role-large-heal",
    DAMAGER = "groupfinder-icon-role-large-dps",
}
local NEWCOMER_ATLAS = "newplayerchat-chaticon-newcomer"
local ROLE_ICON_SIZE, NEWCOMER_ICON_SIZE = 36, 30
-- button -> owned icon texture; never stored on Blizzard's button.
local flatIcons = setmetatable({}, { __mode = "k" })
ForeverGroupFinder.flatIcons = flatIcons

local function ShowFlatIcon(button, atlas, size)
    local normal = Safety.Call(button, "GetNormalTexture")
    if not normal or not CanPaintTarget(button) or not CanPaintTarget(normal) then return end
    local icon = flatIcons[button]
    if not icon then
        icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER")
        flatIcons[button] = icon
    end
    icon:SetAtlas(atlas, false)
    icon:SetSize(size, size)
    icon:Show()
    NS.Cosmetics.Fade(normal, OWNER)
end

local function SkinRoleButton(button)
    if not button then return end
    Fade(button.Background)
    local roleID = Safety.Field(button, "roleID")
    local atlas = Safety.Public(roleID) and ROLE_ATLASES[roleID]
    if atlas then ShowFlatIcon(button, atlas, ROLE_ICON_SIZE) end
    NS.Checkmarks.TrackFrame(button, OWNER)
end

local function FadeCornerNewcomer(region, own)
    if region ~= own and Safety.Read(region, "GetAtlas") == NEWCOMER_ATLAS then Fade(region) end
end

local function SkinNewPlayerButton(button)
    if not button then return end
    ShowFlatIcon(button, NEWCOMER_ATLAS, NEWCOMER_ICON_SIZE)
    if flatIcons[button] then Kit.ForEachRegion(button, FadeCornerNewcomer, flatIcons[button]) end
    local check = Kit.Path(button, "CheckButton")
    if check then NS.Checkmarks.TrackFrame(check, OWNER) end
end

local function OnGroupRoleUpdated(button)
    if not Enabled() or not Safety.Public(button) or not button then return end
    if button == Kit.Path(_G.LFGListingFrame, "GroupRoleButtons", "RoleIcon") then SkinRoleButton(button) end
end

local function SkinRoleButtons(listing)
    local buttons = Kit.Path(listing, "SoloRoleButtons", "RoleButtons")
    if type(buttons) == "table" then
        for index = 1, #buttons do SkinRoleButton(buttons[index]) end
    end
    SkinRoleButton(Kit.Path(listing, "GroupRoleButtons", "RoleIcon"))
    SkinNewPlayerButton(Kit.Path(listing, "NewPlayerFriendlyButton"))
end

local function SkinFooter(pane, left, right)
    if left and right then SkinBand(pane, left, right) end
    SkinButton(left)
    SkinButton(right, PRIMARY_SPEC)
end

local function SkinListing(listing)
    SkinPortraitPanel(listing)
    local roles = Kit.Path(listing, "RolesSection")
    if roles and CanPaintTarget(roles) then Kit.Ensure(ForeverGroupFinder, roles, BAND_SPEC) end
    FadeRoleBackground(roles)
    FadeInset(listing.Inset)
    Fade(listing.DividerFrame and listing.DividerFrame.Divider)
    FadeListChrome(listing.ActivityView)
    SkinRoleButtons(listing)
    SkinFooter(listing, listing.BackButton, listing.PostButton)
    SkinButton(Kit.Path(listing, "GroupRoleButtons", "RolePollButton"))
    SkinButton(Kit.Path(listing, "GroupRoleButtons", "RoleDropdown"), FILTER_SPEC)
    SkinCategoryCards()
    local activity = listing.ActivityView
    if not activity then return end
    SkinFrame(activity, CONTENT_MODE)
    SkinButton(activity.PlayStyleDropdown, FILTER_SPEC)
    SkinButton(activity.VoiceChatDropdown, FILTER_SPEC)
    NS.Checkmarks.TrackFrame(Kit.Path(activity, "LevelRangesCheckbox", "Checkbox"), OWNER)
    -- Paint the input container; Blizzard's secure EditBox and its text/paste
    -- restrictions remain under the native input-scrollframe lifecycle.
    SkinFrame(activity.Comment, INPUT_MODE)
    -- This is Blizzard's pooled tree. Its checks and disclosure buttons are
    -- rebound on each initialization, including on collapse and expansion.
end

local function SkinBrowse(browse)
    SkinPortraitPanel(browse)
    Fade(browse.BackgroundArt)
    local browseHeader = Kit.Path(browse, "Bg")
    if browseHeader then SkinBand(browse, browseHeader) end
    FadeListChrome(browse)
    FadeInset(browse.Inset)
    for _, key in ipairs(BROWSE_FILTERS) do
        local control = browse[key]
        if control and CanPaintTarget(control) and Kit.Ensure(ForeverGroupFinder, control, BROWSE_FILTER_SPEC) then
            Fade(control.Background)
            Fade(Safety.Call(control, "GetNormalTexture"))
        end
    end
    SkinButton(browse.RefreshButton)
    SkinFooter(browse, browse.SendMessageButton, browse.GroupInviteButton)
    Browse.Apply(browse, OWNER)
    RegisterRows(browse.ScrollBox, "browse", browse.selectionBehavior)
end

local function SkinWho(who)
    SkinPortraitPanel(who)
    local whoHeader = Kit.Path(who, "headerBackground")
    if whoHeader then SkinBand(who, whoHeader) end
    Fade(who.BackgroundArt)
    Fade(whoHeader)
    Fade(who.insideFrame)
    FadeListChrome(who)
    SkinButton(who.FilterDropdown, FILTER_SPEC)
    SkinButton(who.WhoSearch)
    local search = Kit.Path(who, "EditBox")
    if search and CanPaintTarget(search) then NS.ControlSkin.ApplySearchBox(search, OWNER, SEARCH_SPEC) end
    RegisterRows(who.ScrollBox, "who", who.selectionBehavior)
end

-- Browse and Who own their first visible paint. UpdateTabs also runs after
-- SetShown, covering a native activity filter that interrupts OnShow.
local observed, pending = setmetatable({}, { __mode = "k" }), {}
local paneNames = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }
local painters = { SkinListing, SkinBrowse, SkinWho }

function ForeverGroupFinder.ObservedTabs(parent)
    if ForeverGroupFinder.active and observed[parent] then return paneNames end
end

local function ActivatePane(parent, shownID, shownPane)
    if not ForeverGroupFinder.active or not Safety.Public(parent) or parent ~= Kit.PublicValue(_G.LFGParentFrame)
        or Safety.IsForbidden(parent) then return end
    local id = shownID or parent.selectedTab
    if not Safety.Public(id) then return end
    id = id or 1
    if not painters[id] then return end
    local pane = Kit.PublicValue(Safety.Field(_G, paneNames[id]))
    if not pane or (shownPane and shownPane ~= pane) then return end
    if pending[id] then
        if not Enabled() or not CanPaintTarget(parent) or not CanPaintTarget(pane) or Kit.IsHidden(pane) then return end
        pending[id] = nil
        painters[id](pane)
    end
    NS.MenuMotion.ActivateDeferredPane(parent, pane)
end

local function SelectedPane(parent)
    ActivatePane(parent)
end

local function ApplyPanes(parent, ...)
    if not observed[parent] and CanPaintTarget(parent) then
        observed[parent] = Kit.HookFunction(parent, "UpdateTabs", Safety.Isolated(SelectedPane))
    end
    for id = 1, #paneNames do
        local pane = select(id, ...)
        pending[id] = nil
        if Safety.Public(pane) and pane and CanPaintTarget(pane) then
            if observed[parent] and Kit.IsHidden(pane) then
                -- Arm the native first-show fade before its selector runs.
                NS.GenericWindows.TrackMenuMotion(pane, OWNER, false, true)
                pending[id] = true
                if id ~= 1 and Kit.HasShowHandler(pane) then
                    Kit.DeferHidden(pane, ForeverGroupFinder, ActivatePane, parent, id, pane)
                end
            else painters[id](pane) end
        end
    end
end

local function SkinTabs(parent)
    for index = 1, #PANEL_TABS do
        local tab = parent[PANEL_TABS[index]]
        if tab and CanPaintTarget(tab) then
            NS.ControlSkin.ApplyTab(tab, OWNER, TAB_SPEC)
        end
    end
    for index = 1, #MODE_TABS do
        local tab = parent[MODE_TABS[index]]
        local painted, surface
        if tab and CanPaintTarget(tab) then painted, surface = Kit.Ensure(ForeverGroupFinder, tab, SIDE_TAB_SPEC) end
        if painted then
            Kit.FitSideTab(tab, surface)
            Fade(tab.Background)
            Fade(tab.SelectedTexture)
            if tab.TabGlow and CanPaintTarget(tab.TabGlow) then NS.Cosmetics.SuppressVertexAlpha(tab.TabGlow, OWNER) end
            SyncSelection(tab, tab.SelectedTexture)
            HookSelection(tab, "SetChecked")
        end
    end
end

local function InstallHooks()
    local hooks = ForeverGroupFinder.hooks
    if not hooks.category then
        hooks.category = Kit.HookGlobal("LFGListingCategorySelection_UpdateCategoryButtons", OnCategoryButtonsUpdated)
    end
    if not hooks.role then
        hooks.role = Kit.HookGlobal("LFGListingRoleIcon_UpdateRoleTexture", Safety.Isolated(OnGroupRoleUpdated))
    end
    if not hooks.selection then
        hooks.selection = Kit.HookGlobal("LFGBrowseSearchEntry_SetSelection", Safety.Isolated(OnSelectionChanged))
    end
end

SkinLoadedWindow = function()
    if not Enabled() then return false, "disabled" end
    local parent = _G.LFGParentFrame
    local listing, browse, who = CurrentPanes()
    if not Safety.Public(parent) or not Safety.Public(listing) or not Safety.Public(browse)
        or not parent or not listing or not browse then return false, "missing" end
    if NS.IsCombatLocked() and not (Safety.CanCreateRegions(parent) and Safety.CanCreateRegions(listing)
        and Safety.CanCreateRegions(browse)) then return false, "combat" end
    SkinFrame(parent, ROOT_MODE)
    SkinBand(parent)
    SkinTabs(parent)
    -- The eye's stone ring is part of its animated art: an owned bezel covers it.
    local eye = _G.LFGParentFramePortrait
    if Safety.Public(eye) and eye and CanPaintTarget(eye) then Kit.PortraitBezel(eye, eye, OWNER, 0) end
    InstallHooks()
    ApplyPanes(parent, listing, browse, who)
    return true, "applied"
end

local function ApplyLoaded()
    local applied, reason = SkinLoadedWindow()
    if reason == "combat" then
        RequestRefresh()
        return true, "waiting"
    end
    return applied, reason
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", Safety.Isolated(function(_, event, addon)
    if event ~= "ADDON_LOADED" or addon ~= ADDON then return end
    eventFrame:UnregisterEvent("ADDON_LOADED")
    if not ForeverGroupFinder.active then return end
    ApplyLoaded()
end))

function ForeverGroupFinder.Apply()
    -- Blizzard_GroupFinder_VanillaStyle ships with Forever only.
    if not NS.Client.isForever then return true, "disabled" end
    if not NS.GenericWindows.IsCategoryEnabled("group") then
        ForeverGroupFinder.Disable()
        return true, "disabled"
    end
    ForeverGroupFinder.active = true
    -- Waiting for Blizzard's native load needs no paint or protected writes.
    -- Register even in combat, so a load after combat ends is still observed.
    if not Kit.PublicValue(_G.LFGParentFrame) then
        if NS.Client.HasAddOn(ADDON) == false then return true, "unavailable" end
        eventFrame:RegisterEvent("ADDON_LOADED")
        return true, "waiting"
    end
    return ApplyLoaded()
end

function ForeverGroupFinder.Disable()
    ForeverGroupFinder.active = false
    eventFrame:UnregisterEvent("ADDON_LOADED")
    NS.CombatGate.Cancel(OWNER .. ":refresh")
    pending[1], pending[2], pending[3] = nil, nil, nil
    Kit.CancelHidden(ForeverGroupFinder)
    Browse.Disable()
    for scrollBox, registration in pairs(ForeverGroupFinder.scrollBoxes) do
        Kit.UnregisterRowCallback(scrollBox, registration.event, registration)
        ForeverGroupFinder.scrollBoxes[scrollBox] = nil
    end
    for frame in pairs(ForeverGroupFinder.surfaces) do NS.Surface.SetVisible(frame, false) end
    -- The native role icons come back with the owner's Cosmetics restore.
    for _, icon in pairs(flatIcons) do icon:Hide() end
    Kit.HidePortraitBezels(OWNER)
    return NS.GenericWindows.Disable(OWNER)
end

return ForeverGroupFinder
