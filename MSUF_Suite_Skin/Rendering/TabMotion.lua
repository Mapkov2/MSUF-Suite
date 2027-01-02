local _, NS = ...

local Tabs = { hooked = setmetatable({}, { __mode = "k" }) }
NS.TabMotion = Tabs
local Safety = NS.Safety
local methods = { "SetTabSelected", "SetSelected" }
local mailTabs = {}
-- TabSystem broadcasts SetTabSelected to every sibling, several times per
-- switch. GetTime() is frame-stable: a selection this frame already painted
-- (and a surface that still shows it) only repairs what native code rewrites.
-- Native panel tabs also reuse current material across frames.
local paintedAt = setmetatable({}, { __mode = "k" })
local paintedSelected = setmetatable({}, { __mode = "k" })

local function PaintSelection(tab, selected)
    local state = NS.ControlSkin.states[tab]
    if not state or not state.enabled or Safety.IsForbidden(tab) or Safety.GetProtection(tab) then return end
    local now = GetTime()
    local repeated = paintedAt[tab] == now and paintedSelected[tab] == selected
    if state.kind == "panelTab" then
        -- Legacy panels rebroadcast every sibling on each EnableTab. Reuse
        -- the paint across frames only while that same material is current.
        if NS.Surface.IsWarm(tab, state.spec, selected, true) and NS.ControlSkin.RepairBindings(tab) then
            paintedAt[tab], paintedSelected[tab] = now, selected
            if selected and not repeated then NS.MenuMotion.SelectionChanged(tab) end
            return
        end
    elseif repeated then
        local surface = NS.Registry.GetSurface(tab)
        if surface and surface.active == selected and surface.visible ~= false
            and NS.ControlSkin.RepairBindings(tab) then return end
    end
    paintedAt[tab] = NS.ControlSkin.Refresh(tab, selected, true) and now or nil
    paintedSelected[tab] = selected
    if selected then NS.MenuMotion.SelectionChanged(tab) end
end

local function PaintMailTabs()
    for tab, selected in pairs(mailTabs) do
        mailTabs[tab] = nil
        if Safety.Read(tab, "IsVisible") == true then PaintSelection(tab, selected) end
    end
end

local function Update(tab, selected)
    if not Safety.Public(tab) or not Safety.Public(selected) or type(selected) ~= "boolean" then return end
    if NS.Client.isForever and tab ~= nil
        and (tab == Safety.Field(_G, "MailFrameTab1") or tab == Safety.Field(_G, "MailFrameTab2")) then
        -- MailFrame_Show selects the Inbox tab before its protected reading emote.
        local state = NS.ControlSkin.states[tab]
        if state and state.enabled then
            mailTabs[tab] = selected
            NS.Registry.QueueJob(PaintMailTabs)
        end
    else
        PaintSelection(tab, selected)
    end
end

local function Selected(tab) Update(tab, true) end
local function Deselected(tab) Update(tab, false) end

-- Contacts, Macros and the PvP match filters use the same nine atlas slices.
-- Leave visibility alone: legacy tabs expose selection via MiddleActive:IsShown().
local tabSlices = setmetatable({}, { __mode = "k" })
local stockAtlas = {
    ["uiframe-tab-left"] = true, ["_uiframe-tab-center"] = true, ["uiframe-tab-right"] = true,
    ["uiframe-activetab-left"] = true, ["_uiframe-activetab-center"] = true, ["uiframe-activetab-right"] = true,
}

local function IsTabGroup(parent, frame, key)
    if not Safety.Public(frame) or not frame or Safety.IsForbidden(frame) then return false end
    local group = Safety.Field(frame, key)
    return Safety.Public(group) and parent == group
end

local function IsWindowTab(tab)
    local parent = Safety.Read(tab, "GetParent")
    if not parent then return false end
    local frame = Safety.Field(_G, "FriendsFrame")
    if Safety.Public(frame) and parent == frame then return true end
    local macro = Safety.Field(_G, "MacroFrame")
    if Safety.Public(macro) and parent == macro then return true end
    return IsTabGroup(parent, FriendsTabHeader, "TabSystem")
        or IsTabGroup(parent, PVPMatchResults, "tabGroup")
        or IsTabGroup(parent, PVPMatchScoreboard, "TabGroup")
end

local TabArt = {}

local function CanFadeSlice(tab, region)
    return Safety.CanDecorate(region, true) and Safety.ReadableScalar(region, "GetParent") == tab
end

function TabArt.Owns(tab, region)
    local key = tabSlices[region]
    if not key or not CanFadeSlice(tab, region) or not IsWindowTab(tab) then return false end
    local current = tab[key]
    if Safety.Public(current) and current == region then return true end
    -- A replacement can keep the same parent or move to another slot.
    for i = 1, #TabArt.fields do
        key = TabArt.fields[i]
        current = tab[key]
        if Safety.Public(current) and current == region then
            tabSlices[region] = key
            return true
        end
    end
    return false
end

-- A native alpha change need not pass through a Lua setter. Detach the
-- actual bevel, keeping size, anchors and the top tabs' flipped coordinates.
local function DetachAtlas(state, region)
    local atlas = Safety.Read(region, "GetAtlas")
    if not stockAtlas[atlas] or not Safety.HasMethod(region, "SetAtlas")
        or not Safety.HasMethod(region, "GetTexture") or not Safety.HasMethod(region, "SetTexture") then return end
    state.tabAtlases = state.tabAtlases or setmetatable({}, { __mode = "k" })
    state.tabAtlases[region] = atlas
    region:SetTexture(nil)
end

function TabArt.Restore(tab, state)
    local atlases = state.tabAtlases
    if not atlases then return end
    for region, atlas in pairs(atlases) do
        if TabArt.Owns(tab, region) then
            local current = Safety.Call(region, "GetTexture")
            local replacement = Safety.Call(region, "GetAtlas")
            if Safety.Public(current) and Safety.Public(replacement) and current == nil and replacement == nil then
                region:SetAtlas(atlas, false, nil, false)
            end
        end
        atlases[region] = nil
    end
end

local function Suppress(faded, region, alpha)
    -- Only while we write, relinquish the claim read by the post-hook.
    -- A later native write (including zero) becomes the new restore value.
    if alpha ~= 0 then
        faded[region] = nil
        region:SetAlpha(0)
    end
    faded[region] = alpha
end

local function NativeOpacity(region, value)
    if not Safety.Public(region) or not Safety.Public(value) then return end
    local tab = Safety.Read(region, "GetParent")
    local state = tab and NS.ControlSkin.states[tab]
    if not state or not state.enabled or state.tabArt ~= TabArt or not state.faded
        or state.faded[region] == nil or not Safety.CanDecorate(tab, state.spec.allowImplicitProtected)
        or not TabArt.Owns(tab, region) then return end
    local alpha = Safety.Read(region, "GetAlpha")
    if type(alpha) == "number" then Suppress(state.faded, region, alpha) end
end

local function NativeTint(region, _, _, _, alpha)
    NativeOpacity(region, alpha)
end

function TabArt.Fade(tab, region, names, index, state, alpha)
    -- Track verified this tab on initial adoption. Later repairs may see
    -- a new parent and must recheck it before touching any replacement.
    if (state.enabled and not IsWindowTab(tab)) or not CanFadeSlice(tab, region) then return false end
    local first = not tabSlices[region]
    if first and Safety.ReadableScalar(region, "GetObjectType") ~= "Texture" then return false end
    if state.faded[region] == nil then DetachAtlas(state, region) end
    -- Do the initial write before installing hooks on the native texture.
    Suppress(state.faded, region, alpha)
    tabSlices[region] = names[index]
    if first then
        TabArt.fields = names
        hooksecurefunc(region, "SetAlpha", NativeOpacity)
        hooksecurefunc(region, "SetVertexColor", NativeTint)
    end
    return true
end

-- The initial generic walk can precede both the selection and native page
-- layout. One shared follow-up repairs late art without walking the window.
local pending = {}
local FirstShow
local function WatchFirstShow(tab, state)
    if state.panelShowHooked then return end
    Safety.HookScript(tab, "OnShow", FirstShow)
    state.panelShowHooked = true
end

local function SettlePanels()
    for tab, owner in pairs(pending) do
        pending[tab] = nil
        local state = NS.ControlSkin.states[tab]
        if state and state.enabled and state.owner == owner and state.spec.panelTab then
            local visible = Safety.Read(tab, "IsVisible")
            if visible == true then
                state.panelSettled = NS.ControlSkin.RepairBindings(tab, true)
            elseif visible == false and not Safety.GetProtection(tab) then
                -- An immediate close can precede this first layout pass.
                WatchFirstShow(tab, state)
            end
        end
    end
end

FirstShow = function(tab)
    local state = NS.ControlSkin.states[tab]
    if state and state.enabled and not state.panelSettled and state.owner and state.spec.panelTab then
        pending[tab] = state.owner
        NS.Registry.QueueJob(SettlePanels)
    end
end

function Tabs.Track(tab, state)
    if Tabs.hooked[tab] then
        if not state or state.enabled then return end
    else
        if Safety.HasMethod(tab, "IsPurchaseTab") then return end
        Tabs.hooked[tab] = true
        for index = 1, #methods do
            local method = methods[index]
            if Safety.HasMethod(tab, method) then hooksecurefunc(tab, method, Update) end
        end
    end
    if state and state.spec.panelTab and state.owner then
        state.tabArt = IsWindowTab(tab) and TabArt or nil
        state.panelSettled = nil
        if Safety.Read(tab, "IsVisible") == true then
            pending[tab] = state.owner
            NS.Registry.QueueJob(SettlePanels)
        else
            WatchFirstShow(tab, state)
        end
    end
end
NS.ControlSkin.SetTabMotionProvider(Tabs.Track)
NS.Registry.AddListener(Tabs, function() wipe(paintedAt) end)
-- SharedXML's legacy updater reaches these for mouse, keyboard and code paths.
hooksecurefunc("PanelTemplates_SelectTab", Selected)
hooksecurefunc("PanelTemplates_DeselectTab", Deselected)
hooksecurefunc("PanelTemplates_SetDisabledTabState", Deselected)
