local _, NS = ...

-- Native-preserving Inspect coverage verified against Gethe/wow-ui-source
-- upstream/live at 027d26c3406d3de2cbd2b1f67d468fe033a1bcd4:
--
--   Blizzard_InspectUI/Mainline/Blizzard_InspectUI.xml
--   Blizzard_InspectUI/Mainline/Blizzard_InspectUI.lua
--   Blizzard_InspectUI/Mainline/InspectPaperDollFrame.xml
--   Blizzard_InspectUI/Mainline/InspectPaperDollFrame.lua
--
-- Blizzard keeps ownership of inspected-unit data, the model/faction fallback,
-- item icons, quality state, sockets, tabs, scripts and geometry. This adapter
-- only replaces explicitly named decorative chrome with reversible surfaces.
-- Owner state, deferral and the shared primitives come from PaperDollChrome
-- (PaperDollChrome.lua).
local Chrome = NS.PaperDollChrome
local Field = NS.Safety.Field
local Call = NS.Safety.Call
local Kit = NS.AdapterKit
local Fade, Attach = Chrome.Fade, Chrome.Attach

local DEFAULT_OWNER = "blizzardWindows"
local MODEL_SPEC = Chrome.Spec("card", 6, 0)

local modelArtNames = {
    "InspectModelFrameBackgroundTopLeft",
    "InspectModelFrameBackgroundTopRight",
    "InspectModelFrameBackgroundBotLeft",
    "InspectModelFrameBackgroundBotRight",
    "InspectModelFrameBorderTopLeft",
    "InspectModelFrameBorderTopRight",
    "InspectModelFrameBorderBottomLeft",
    "InspectModelFrameBorderBottomRight",
    "InspectModelFrameBorderLeft",
    "InspectModelFrameBorderRight",
    "InspectModelFrameBorderTop",
    "InspectModelFrameBorderBottom",
    "InspectModelFrameBorderBottom2",
}

local slotNames = {
    "InspectHeadSlot",
    "InspectNeckSlot",
    "InspectShoulderSlot",
    "InspectBackSlot",
    "InspectChestSlot",
    "InspectShirtSlot",
    "InspectTabardSlot",
    "InspectWristSlot",
    "InspectHandsSlot",
    "InspectWaistSlot",
    "InspectLegsSlot",
    "InspectFeetSlot",
    "InspectFinger0Slot",
    "InspectFinger1Slot",
    "InspectTrinket0Slot",
    "InspectTrinket1Slot",
    "InspectMainHandSlot",
    "InspectSecondaryHandSlot",
    -- Forever only (Blizzard_InspectUI/Camelot/InspectPaperDollFrame.xml:310).
    "InspectRangedSlot",
}

-- Forever's Inspect mode tabs (Camelot/Blizzard_InspectUI.xml:4-11, 54-75) use
-- LargeSideTabButtonTemplate, a Frame: the ControlSkin button path refuses it
-- (Surface.SkinOwnedButton needs the button state-texture setters). They get a
-- surface; the native HIGHLIGHT layer keeps the mouseover.
local SIDE_TAB_SPEC = Chrome.Spec("navigation", 4, 0, false, "navigationActive")
local FOREVER_TAB_KEYS = { "CharacterTab", "PvPTab", "GuildTab" }
local checkedHooks = setmetatable({}, { __mode = "k" })

local function SkinModel(state)
    if not state.active or NS.IsCombatLocked() then return false end
    for index = 1, #modelArtNames do
        Fade(state, _G[modelArtNames[index]])
    end

    -- SetPaperDollBackground owns the race-specific alpha of this black
    -- brightness overlay. Release our previous snapshot first so a native
    -- update can become the new reversible baseline before it is hidden again.
    local overlay = _G.InspectModelFrameBackgroundOverlay
    if overlay and NS.Safety.CanDecorate(overlay, true) then
        NS.Cosmetics.RestoreOwner(state.modelOverlayOwner)
        NS.Cosmetics.Fade(overlay, state.modelOverlayOwner)
    end
    return Attach(state, _G.InspectModelFrame, MODEL_SPEC)
end

-- SidePanelTabButtonMixin:SetChecked shows SelectedTexture for the selected tab
-- (Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua:389-399); the surface
-- follows it, its own art fades. A tab can be switched in combat, where the
-- full pass waits, so the hook moves the selection only.
local function SyncSideTab(tab)
    local surface = NS.Registry.GetSurface(tab)
    if surface and surface.spec == SIDE_TAB_SPEC and surface.visible ~= false then
        NS.Surface.SetActive(tab, Kit.IsShown(Field(tab, "SelectedTexture")))
    end
end

local function SkinSideTab(state, tab)
    if not tab or not Kit.Ensure(state, tab, SIDE_TAB_SPEC) then return false end
    Fade(state, Field(tab, "Background"))
    Fade(state, Field(tab, "SelectedTexture"))
    Kit.SuppressVertexAlpha(state, Field(tab, "TabGlow"))
    SyncSideTab(tab)
    if not checkedHooks[tab] then
        checkedHooks[tab] = Kit.HookFunction(tab, "SetChecked", NS.Safety.Isolated(SyncSideTab))
    end
    return true
end

local function SkinTabs(state)
    if not state.active or NS.IsCombatLocked() then return false end
    if NS.Client.isForever then
        local tabs = Field(Field(_G, "InspectFrame"), "ModeTabs")
        local applied = false
        for index = 1, #FOREVER_TAB_KEYS do
            applied = SkinSideTab(state, Field(tabs, FOREVER_TAB_KEYS[index])) or applied
        end
        return applied
    end
    Chrome.PanelTabs(state, _G.InspectFrame, InspectFrameTab1, InspectFrameTab2, InspectFrameTab3)
    return true
end

local panel

-- InspectPaperDollItemSlotButtonTemplate keeps its icon only as the
-- $parentIconTexture global. Resolved once per slot: slot updates repeat.
local slotIcons = setmetatable({}, { __mode = "k" })

local function SlotIcon(slot)
    local icon = slotIcons[slot]
    if icon == nil then
        local name = Call(slot, "GetName")
        icon = type(name) == "string" and _G[name .. "IconTexture"] or false
        slotIcons[slot] = icon
    end
    return icon or nil
end

local function ApplyNow(state)
    local root = _G.InspectFrame
    if not root or not state.active then return false, "missing" end
    if NS.IsCombatLocked() then return false, "combat" end

    Chrome.Window(state, root)
    Chrome.FadeNineSlice(state, root)
    Chrome.Conceal(state, Field(root, "Bg"))
    Chrome.Conceal(state, Field(root, "TopTileStreaks"))
    Chrome.Conceal(state, Field(root, "Background"))
    Chrome.FadePortraits(state, root, _G.InspectFramePortrait)

    Chrome.SkinInset(state, _G.InspectFrameInset or Field(root, "Inset"))
    SkinModel(state)
    panel:SkinAllSlots(state)
    SkinTabs(state)
    Chrome.Action(state, Field(_G.InspectPaperDollFrame, "ViewButton"))
    Chrome.Action(state, Field(_G.InspectPaperDollItemsFrame, "InspectTalents"))
    NS.CharacterDetails.Apply(root, "inspect", state.owner)
    -- Inspect skips the generic adapter, which normally attaches the shared
    -- window controls. Keep its scale grip available after load-on-demand.
    NS.WindowControls.Attach(root, state.owner)
    NS.MenuMotion.Track(root, state.owner, false, true)
    panel.InstallHooks()
    return true, "applied"
end

panel = Chrome.New({
    prefix = "inspect-panel",
    addon = "Blizzard_InspectUI",
    rootName = "InspectFrame",
    slotNames = slotNames,
    applyNow = ApplyNow,
    applyOrWait = function(state)
        if _G.InspectFrame then ApplyNow(state) else panel:ScheduleLoad() end
    end,
    initState = function(state)
        state.modelOverlayOwner = tostring(state.owner) .. ":inspect-model-overlay"
    end,
    slotIcon = SlotIcon,
})
panel.skinAllSlots = function(state) return panel:SkinAllSlots(state) end

local InspectPanel = {
    owners = panel.owners,
    exactSlots = panel.exactSlots,
    hooks = {},
}
NS.InspectPanel = InspectPanel

local function OnSlotUpdated(slot) panel:RefreshSlot(slot) end
local function OnTabsSwitched() panel:ForActiveOwners("tabs", SkinTabs) end

local function OnPaperDollBackground(model)
    if model == _G.InspectModelFrame then
        panel:ForActiveOwners("model", SkinModel)
    end
end

-- Blizzard calls these through their globals.
local globalHooks = {
    { "InspectPaperDollItemSlotButton_Update", OnSlotUpdated },
    { "InspectSwitchTabs", OnTabsSwitched },
    { "SetPaperDollBackground", OnPaperDollBackground },
}

function panel.InstallHooks()
    local hooks = InspectPanel.hooks
    for index = 1, #globalHooks do
        local name, callback = globalHooks[index][1], globalHooks[index][2]
        if not hooks[name] and type(_G[name]) == "function" then
            hooksecurefunc(name, callback)
            hooks[name] = true
        end
    end
end

function InspectPanel.Apply(owner)
    return panel:Activate(owner or DEFAULT_OWNER)
end

function InspectPanel.Disable(owner)
    owner = owner or DEFAULT_OWNER
    local state = panel.owners[owner]
    if not state then return true end
    if NS.IsCombatLocked() then return false, "combat" end

    state.active = false
    local root = _G.InspectFrame
    if root then NS.MenuMotion.Release(owner, root) end
    NS.CharacterDetails.Disable(root, owner)
    panel:Release(state)
    NS.Cosmetics.RestoreOwner(state.modelOverlayOwner)
    -- The parent blizzardWindows adapter restores shared IconSkin,
    -- ControlSkin and Cosmetics ownership once through GenericWindows.
    return true
end

return InspectPanel
