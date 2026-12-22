local _, NS = ...

-- Bounded late-lifecycle coverage for a small set of Retail windows whose
-- material art or pooled descendants are created/refreshed after the normal
-- catalog pass. Contracts were verified against Gethe/wow-ui-source
-- upstream/live 8ea15b61e45c0ed4eba01439c90757f86eb78d34:
--
--   Blizzard_UIPanels_Game/Mainline/QuestFrameTemplates.xml, GossipFrame.xml,
--     BankFrame.lua, BankFrame.xml, ContainerFrame.lua and ContainerFrame.xml
--   Blizzard_Professions/Blizzard_ProfessionsFrame.lua,
--     Blizzard_ProfessionsCrafting.lua, Blizzard_ProfessionsCrafterOrderPage.lua
--     and Blizzard_ProfessionsCrafterOrderView.lua
--   Blizzard_ProfessionsCustomerOrders/*.lua and *.xml
--   Blizzard_Collections/Mainline/Blizzard_WarbandSceneCollection.lua/.xml,
--     Blizzard_PagedContent/Blizzard_PagedContentFrame.lua and
--     Blizzard_SharedXML/Mainline/SharedCollectionTemplates.xml
--   Blizzard_GenericTraitUI/Blizzard_GenericTraitFrame.lua/.xml
--
-- Blizzard continues to own data, visibility, geometry, scripts, attributes,
-- semantic textures and selection state. All paint work is outside combat;
-- permanent secure hooks and callbacks are installed once and are inert when
-- no owner is active. No timer, polling loop or frame OnUpdate is installed.
--
-- This file owns the owner lifecycle and the quest, gossip, bank and warband
-- windows; DeepWindowsProfessions.lua adds the profession, customer-order
-- and generic-trait windows.
local DeepWindows = {
    waiting = {},
    hooks = {},
    pagedCallbacks = setmetatable({}, { __mode = "k" }),
    warbandSurfaces = setmetatable({}, { __mode = "k" }),
}
NS.DeepWindows = DeepWindows

local Safety = NS.Safety
local Field = Safety.Field
local Dispatch = Safety.Dispatch
local Kit = NS.AdapterKit
local Path = Kit.Path
local Fade = Kit.Fade

local DEFAULT_OWNER = "blizzardWindows"
local BANK_TAB_LIMIT = 32
local BANK_ITEM_LIMIT = 128
local WARBAND_CARD_LIMIT = 64

local UI_PANELS_ADDON = "Blizzard_UIPanels_Game"
local COLLECTIONS_ADDON = "Blizzard_Collections"

local BANK_TAB_SPEC = {
    role = "navigation",
    activeRole = "navigationActive",
    radius = 4,
    inset = 0,
    regions = { "Border" },
    allowImplicitProtected = true,
}

local BANK_SLOT_SPEC = {
    role = "button", radius = 4, inset = 1, interactive = false, motion = false,
}
local BANK_PAGE_SPEC = Kit.SurfaceSpec("navigation", 6, 1, false, false, true, "navigationActive")
BANK_PAGE_SPEC.selectionEdge = true
local BANK_MONEY_SPEC = Kit.SurfaceSpec("status", 4)
local BANK_STRIP_ART = { "TopBackgroundStrip", "TopBackgroundStripBottomEdge" }

local WARBAND_CARD_SPEC = {
    role = "card",
    activeRole = "navigationActive",
    radius = 6,
    inset = 1,
    listItem = true,
    allowImplicitProtected = true,
}

local QUEST_PANELS = {
    "QuestFrameRewardPanel",
    "QuestFrameProgressPanel",
    "QuestFrameDetailPanel",
    "QuestFrameGreetingPanel",
    "QuestLogPopupDetailFrame",
}

local MATERIAL_FIELDS = {
    "MaterialTopLeft",
    "MaterialTopRight",
    "MaterialBotLeft",
    "MaterialBotRight",
    "SealMaterialBG",
}

local GOSSIP_MATERIAL = {
    { "MaterialTopLeft" },
    { "MaterialTopRight", "GossipFrameGreetingPanelMaterialTopRight" },
    { "MaterialBotLeft", "GossipFrameGreetingPanelMaterialBotLeft" },
    { "MaterialBotRight", "GossipFrameGreetingPanelMaterialBotRight" },
}


local WARBAND_CARD_FIELDS = {
    "Icon", "Name", "NameBackground", "Border", "SlotFavorite", "HighlightTexture",
}

local function CategoryEnabled(category)
    return NS.GenericWindows.IsCategoryEnabled(category)
end

local function CanCreateRegions(target)
    return Safety.CanCreateRegions(target, true)
end

local SkinWarbandCard

-- Owner state per parent owner; deferral keys are deep-windows:<owner>:<suffix>.
local Owners = Kit.NewOwners({
    prefix = "deep-windows",
    default = DEFAULT_OWNER,
    keyField = "parentOwner",
    init = function(state, parentOwner)
        state.owner = tostring(parentOwner) .. ":deep-windows"
        -- Surfaces attached through Kit.Attach/Kit.Ensure (Forever rank bars).
        state.surfaces = Kit.WeakSet()
        state.cardSurfaces = Kit.WeakSet()
        state.cardsVisited = 0
        state.cardsDecorated = 0
        -- Built once per owner, not per refresh. Returning true ends the
        -- page walk after WARBAND_CARD_LIMIT cards.
        state.visitCard = function(card)
            state.cardsVisited = state.cardsVisited + 1
            if SkinWarbandCard(state, card) then state.cardsDecorated = state.cardsDecorated + 1 end
            return state.cardsVisited >= WARBAND_CARD_LIMIT
        end
    end,
})
DeepWindows.owners = Owners.owners


local function FadeMaterialPanel(state, panel)
    if not panel then return 0 end
    local faded = 0
    for index = 1, #MATERIAL_FIELDS do
        if Fade(state, Field(panel, MATERIAL_FIELDS[index])) then
            faded = faded + 1
        end
    end
    return faded
end

local function SetQuestText(state, active)
    local questText = NS.QuestText
    local method = active and questText.Activate or questText.Deactivate
    method(_G.QuestFrame, state.owner)
    method(_G.GossipFrame, state.owner)
    method(_G.QuestLogPopupDetailFrame, state.owner)
end

local function ApplyQuestAndGossip(state)
    if not state or not state.active then return false, "disabled" end
    if not CategoryEnabled("quest") then
        SetQuestText(state, false)
        return true, "disabled"
    end
    if NS.IsCombatLocked() then return false, "combat" end

    local faded = 0
    for index = 1, #QUEST_PANELS do
        faded = faded + FadeMaterialPanel(state, _G[QUEST_PANELS[index]])
    end
    SetQuestText(state, true)

    local greeting = Field(_G.GossipFrame, "GreetingPanel")
    for index = 1, #GOSSIP_MATERIAL do
        local keys = GOSSIP_MATERIAL[index]
        local region = Field(greeting, keys[1]) or (keys[2] and _G[keys[2]])
        if Kit.ParentIs(region, greeting) and NS.Cosmetics.FadeDecoration(region, state.owner) then
            faded = faded + 1
        end
    end

    return faded > 0, faded > 0 and "applied" or "missing"
end


-- apply(state, a, b) for every active owner while the category is enabled.
-- These run from Blizzard's lifecycle hooks, so each owner's pass is its
-- own error boundary and a raising pass never reaches Blizzard's caller.
local function ForActiveOwners(category, apply, a, b, allowCombat)
    if (not allowCombat and NS.IsCombatLocked()) or not CategoryEnabled(category) then return end
    for _, state in pairs(DeepWindows.owners) do
        if state.active then Dispatch(apply, state, a, b) end
    end
end


-- Pooled row templates only: Blizzard creates those rows later from the
-- (then hooked) mixin, so each new row carries the hook.
local function HookMixin(key, mixinName, methodName, callback)
    if DeepWindows.hooks[key] then return true end
    if not Kit.HookFunction(_G[mixinName], methodName, callback) then return false end
    DeepWindows.hooks[key] = true
    return true
end

-- Paged content fires OnUpdate after each page change and content rebuild.
local function RegisterPagedCallback(frame, callback)
    if not frame or DeepWindows.pagedCallbacks[frame] then return end
    local event = Path(_G.PagedContentFrameBaseMixin, "Event", "OnUpdate")
    if type(event) == "string" and Safety.Invoke(frame, "RegisterCallback", event, callback, DeepWindows) then
        DeepWindows.pagedCallbacks[frame] = true
    end
end


-- A post-hook on Blizzard's function: the bag renderer is its own error
-- boundary so a raising pass never reaches ContainerFrame_GenerateFrame's caller.
local function DispatchContainerGenerate(frame)
    local callback = DeepWindows.containerGenerateCallback
    if callback then Dispatch(callback, frame) end
end

-- CommonMenus owns the exact bag renderer and active-owner gate. This audited
-- adapter owns the sole irreversible post-hook so every permanent lifecycle
-- hook remains centralized in the project's allowlisted files.
function DeepWindows.InstallContainerGenerateHook(callback)
    if type(callback) ~= "function" then return false end
    if DeepWindows.hooks.containerGenerate then return true end
    if not Kit.HookGlobal("ContainerFrame_GenerateFrame", DispatchContainerGenerate) then
        return false
    end
    DeepWindows.containerGenerateCallback = callback
    DeepWindows.hooks.containerGenerate = true
    return true
end

-- IconSkin reads the native quality border only while it skins. Repaint a
-- border IconSkin owns (bags, bank, catalog item buttons) from the one
-- Blizzard just set; on an owned button that creates no regions and no tables.
local function RepaintItemBorder(button)
    local iconState = NS.IconSkin.GetState(button)
    local owner = NS.IconSkin.GetOwner(button)
    if owner == nil or not iconState then return end
    Kit.SkinItemIcon(button, owner, iconState.icon, iconState.nativeBorder, true)
end

-- In combat the owned border takes the new quality as paint only.
local function RefreshItemBorder(button)
    Dispatch(NS.IsCombatLocked() and NS.IconSkin.Repaint or RepaintItemBorder, button)
end

local mailItemBorders = Kit.WeakSet()
local function RepaintMailItemBorders()
    for button in pairs(mailItemBorders) do
        mailItemBorders[button] = nil
        if NS.IconSkin.GetOwner(button) ~= nil and not Kit.IsHidden(button) then RefreshItemBorder(button) end
    end
end

local function OnItemQualitySet(button)
    if NS.IconSkin.GetOwner(button) == nil then return end
    if NS.Client.isForever and Safety.Read(Safety.Field(_G, "MailFrame"), "IsShown") == true then
        mailItemBorders[button] = true
        NS.Registry.QueueJob(RepaintMailItemBorders)
        return
    end
    RefreshItemBorder(button)
end

-- Every item button takes its quality border from the global
-- SetItemButtonQuality (Blizzard_ItemButton, Retail and Forever):
-- ContainerFrameMixin:UpdateItems (also after BAG_UPDATE and item data that
-- loads while the bag is open), BankPanelItemButtonMixin:Refresh and the
-- other item windows. The post-hook is permanent and inert without owners.
function DeepWindows.InstallItemQualityHook()
    if DeepWindows.hooks.itemQuality then return true end
    if not Kit.HookGlobal("SetItemButtonQuality", OnItemQualitySet) then return false end
    DeepWindows.hooks.itemQuality = true
    return true
end


local function SkinBankTab(state, tab, panel)
    if not state or not state.active or not tab or not panel
        or not Kit.ParentIs(tab, panel) or not Field(tab, "tabData")
        or NS.IsCombatLocked() or not CategoryEnabled("inventory") then
        return false
    end
    return NS.ControlSkin.ApplyTab(tab, state.owner, BANK_TAB_SPEC) ~= nil
end

local function SkinBankSlot(state, button, parent)
    if not Kit.ParentIs(button, parent) then return false end

    -- The bank refreshes an existing texture's atlas in place. Keep its
    -- native click states, lock badge and overlays and replace only the plate.
    if not state.surfaces[button] then
        if not Kit.Ensure(state, button, BANK_SLOT_SPEC) then return false end
        Fade(state, Safety.Call(button, "GetNormalTexture"))
        Fade(state, Field(button, "Background"))
    end

    -- SetItemButtonQuality repaints an owned border when the contents change.
    if NS.IconSkin.GetOwner(button) == state.owner then return true end
    local icon = Field(button, "icon")
    local qualityBorder = Field(button, "IconBorder")
    if icon and qualityBorder then Kit.SkinItemIcon(button, state.owner, icon, qualityBorder, true) end
    return true
end

-- The grid keeps its entries on the page view and docks headers on itself.
local function SkinBankGridSlot(state, button, grid)
    return SkinBankSlot(state, button, Kit.ParentIs(button, grid) and grid or Field(grid, "View1"))
end

local function SkinBankPage(state, tab, bank)
    if not Kit.ParentIs(tab, bank) then return false end
    local selected = Field(tab, "SelectedTexture")
    if not state.surfaces[tab] then
        local painted, surface = Kit.Ensure(state, tab, BANK_PAGE_SPEC)
        if not painted then return false end
        Kit.FitSideTab(tab, surface)
        Fade(state, Field(tab, "Background"))
        Fade(state, selected)
        Kit.SuppressVertexAlpha(state, Field(tab, "TabGlow"))
    end
    NS.Surface.SetActive(tab, Safety.Read(selected, "IsShown") == true)
    return true
end

-- Skins at most limit active pool objects; returns how many were skinned.
local function SkinPool(state, pool, panel, limit, skin, enumerate)
    enumerate = enumerate or "EnumerateActive"
    if type((Field(pool, enumerate))) ~= "function" then return 0 end
    local visited, decorated = 0, 0
    for object in pool[enumerate](pool) do
        if visited >= limit then break end
        visited = visited + 1
        if skin(state, object, panel) then decorated = decorated + 1 end
    end
    return decorated
end

local function SkinBankChrome(state, bank, panel)
    if state.bankChrome == bank then return end
    state.bankChrome = bank
    if NS.Client.isForever then
        Kit.FadeAtlas(state, bank, "bank-divider")
        Fade(state, Field(panel, "BankDivider"))
        Kit.FadeFields(state, Field(panel, "TopBackgroundStripHost"), BANK_STRIP_ART)
    end
    local border = Path(panel, "MoneyFrame", "Border")
    if Kit.Ensure(state, border, BANK_MONEY_SPEC) then Kit.FadeNativeTextures(state, border) end
    NS.WindowActionSkin.Apply(Field(bank, "CloseButton"), state.owner, "close")
end

local function ApplyBank(state)
    if not state or not state.active then return false, "disabled" end
    if not CategoryEnabled("inventory") then return true, "disabled" end
    if NS.IsCombatLocked() then return false, "combat" end
    local bank = Field(_G, "BankFrame")
    local panel = Field(bank, "BankPanel")
    if not panel then return false, "missing" end
    if Kit.IsHidden(bank) then return true, "waiting" end

    SkinBankChrome(state, bank, panel)
    local decorated = SkinPool(state, Field(panel, "itemButtonPool"), panel, BANK_ITEM_LIMIT, SkinBankSlot)
    if NS.Client.isForever then
        decorated = decorated + SkinPool(state, Field(bank, "itemButtonBagPool"), bank, BANK_TAB_LIMIT, SkinBankSlot)
        decorated = decorated + SkinPool(state, Field(bank, "bankPageTabPool"), bank, BANK_TAB_LIMIT, SkinBankPage)
        local grid = Field(panel, "PaginatedContainerGrid")
        decorated = decorated + SkinPool(state, grid, grid, BANK_ITEM_LIMIT, SkinBankGridSlot, "EnumerateValidEntries")
        decorated = decorated + SkinPool(state, grid, grid, BANK_TAB_LIMIT, SkinBankGridSlot, "EnumerateValidHeaders")
    end
    if SkinBankTab(state, Field(panel, "PurchaseTab"), panel) then decorated = decorated + 1 end
    decorated = decorated + SkinPool(state, Field(panel, "bankTabPool"), panel,
        BANK_TAB_LIMIT, SkinBankTab)
    return true, decorated > 0 and "applied" or "waiting"
end

local function RefreshBankTab(tab)
    local panel = Path(_G.BankFrame, "BankPanel")
    if panel and Kit.ParentIs(tab, panel) then
        ForActiveOwners("inventory", SkinBankTab, tab, panel)
    end
end

local function RepaintBank()
    ForActiveOwners("inventory", ApplyBank)
end

local function QueueBankPaint()
    if next(DeepWindows.owners) and CategoryEnabled("inventory") then
        NS.Registry.QueueJob(RepaintBank)
    end
end

local function HookBankRebuild(target, method)
    if not DeepWindows.hooks[method] and Kit.HookFunction(target, method, QueueBankPaint) then
        DeepWindows.hooks[method] = true
    end
end

local function InstallBankHooks()
    -- Gethe live 297d7aaa: Mainline/BankFrame.lua and BankFrame.xml.
    -- Forever bebcb6bf: Mainline/BankFrameTemplates.lua/.xml and Camelot/BankFrame.lua/.xml.
    -- Static XML instances already copied their mixins. Queue a single pass
    -- after native generation, including the nested page and bag rebuilds.
    local bank = Field(_G, "BankFrame")
    HookBankRebuild(Field(bank, "BankPanel"), "GenerateItemSlotsForSelectedTab")
    if NS.Client.isForever then
        HookBankRebuild(bank, "RefreshBagButtons")
        HookBankRebuild(bank, "RefreshPageTabs")
        -- 1.60.2 builds the slots in one paged grid instead (Camelot/BankPanel.lua).
        RegisterPagedCallback(Path(bank, "BankPanel", "PaginatedContainerGrid"), QueueBankPaint)
    end
    HookMixin("bank-tab-init", "BankPanelTabMixin", "Init", RefreshBankTab)
    -- RefreshAllItemsForSelectedTab refreshes each button's border in place.
    DeepWindows.InstallItemQualityHook()
end

SkinWarbandCard = function(state, card)
    if not state or not state.active or not card or NS.IsCombatLocked()
        or not CategoryEnabled("journal") or not CanCreateRegions(card)
        or not Kit.HasFields(card, WARBAND_CARD_FIELDS) then
        return false
    end

    -- Only reuse a card surface this adapter installed with its own spec.
    local existing = NS.Registry.GetSurface(card)
    local record = DeepWindows.warbandSurfaces[card]
    if existing and (not record or record.surface ~= existing
        or existing.spec ~= WARBAND_CARD_SPEC
        or (record.owner and record.owner ~= state.owner)) then
        return false
    end

    local surface = NS.Surface.Attach(card, WARBAND_CARD_SPEC)
    if not surface then return false end

    record = record or {}
    record.surface = surface
    record.owner = state.owner
    DeepWindows.warbandSurfaces[card] = record
    state.cardSurfaces[card] = surface
    Fade(state, Field(card, "NameBackground"))
    Fade(state, Field(card, "Border"))
    return true
end

local function WarbandIcons()
    return Path(_G.WarbandSceneJournal, "IconsFrame", "Icons")
end

local function ApplyWarbandCards(state, icons)
    if not state or not state.active then return false, "disabled" end
    if not CategoryEnabled("journal") then return true, "disabled" end
    if NS.IsCombatLocked() then return false, "combat" end
    icons = icons or WarbandIcons()
    if not icons or icons ~= WarbandIcons() then return false, "missing" end

    state.cardsVisited, state.cardsDecorated = 0, 0
    if not Kit.ForEachRow(icons, state.visitCard) then return false, "missing" end
    return true, state.cardsDecorated > 0 and "applied" or "waiting"
end

function DeepWindows:OnWarbandSceneUpdate()
    local icons = WarbandIcons()
    if icons then ForActiveOwners("journal", ApplyWarbandCards, icons) end
end

local function ApplyCollections(state)
    if not CategoryEnabled("journal") then return true, "disabled" end
    local icons = WarbandIcons()
    if not icons then return false, "missing" end
    RegisterPagedCallback(icons, DeepWindows.OnWarbandSceneUpdate)
    return ApplyWarbandCards(state, icons)
end


-- Adds one sub-apply result to the running applied/waiting counts.
local function Tally(applied, waiting, ok, reason)
    if ok and reason == "waiting" then return applied, waiting + 1 end
    if ok then return applied + 1, waiting end
    return applied, waiting
end

local function ApplyUIPanels(state)
    local attempted, applied, waiting = 0, 0, 0
    if CategoryEnabled("quest") then
        attempted = attempted + 1
        applied, waiting = Tally(applied, waiting, ApplyQuestAndGossip(state))
    end
    if CategoryEnabled("inventory") then
        attempted = attempted + 1
        InstallBankHooks()
        applied, waiting = Tally(applied, waiting, ApplyBank(state))
    end
    if attempted == 0 then return true, "disabled" end
    if applied == attempted then return true, "applied" end
    if applied > 0 then return true, "partial" end
    if waiting > 0 then return true, "waiting" end
    return false, "missing"
end

-- The window families in apply order: quest and bank, professions, customer
-- orders, the warband collection, then generic traits. DeepWindowsProfessions.lua
-- (loads next) adds the specs of the profession, customer-order and
-- generic-trait windows into their places.
local FAMILY_ORDER = {
    UI_PANELS_ADDON,
    "Blizzard_Professions",
    "Blizzard_ProfessionsCustomerOrders",
    COLLECTIONS_ADDON,
    "Blizzard_GenericTraitUI",
    "Blizzard_Deprecated_ArenaUI",
}
local addonSpecs = {}
local addonSpecByName = {}

-- Adds a window family, { addon, relevant(), ready(), apply(state) }, at its
-- place in FAMILY_ORDER.
local function AddAddonSpec(spec)
    addonSpecByName[spec.addon] = spec
    local count = 0
    for index = 1, #FAMILY_ORDER do
        local listed = addonSpecByName[FAMILY_ORDER[index]]
        if listed then
            count = count + 1
            addonSpecs[count] = listed
        end
    end
end

AddAddonSpec({
    addon = UI_PANELS_ADDON,
    relevant = function()
        return CategoryEnabled("quest") or CategoryEnabled("inventory")
    end,
    -- Not load-on-demand (12.1.0, 12.1.5, Forever): loaded before this skin.
    ready = function() return true end,
    apply = ApplyUIPanels,
})
AddAddonSpec({
    addon = COLLECTIONS_ADDON,
    relevant = function() return CategoryEnabled("journal") end,
    ready = function() return _G.WarbandSceneJournal ~= nil end,
    apply = ApplyCollections,
})

local ApplyState

-- ApplyState once after combat, one cached job per owner and suffix.
local function DeferApply(state, suffix)
    return Owners.RunOrDefer(state, suffix, ApplyState)
end

-- Each addon spec is its own error boundary per owner: a raising window is
-- reported and the other windows and owners still apply.
local function ApplyAddonForOwners(spec)
    for _, state in pairs(DeepWindows.owners) do
        if state.active and spec.relevant() then
            if NS.IsCombatLocked() and not spec.allowCombat then
                DeferApply(state, "load-" .. spec.addon)
            else
                Dispatch(spec.apply, state)
            end
        end
    end
end

local function ScheduleAddon(addon)
    if DeepWindows.waiting[addon] then return true end
    if NS.Client.IsAddOnLoaded(addon) then return false end
    DeepWindows.waiting[addon] = true
    EventUtil.ContinueOnAddOnLoaded(addon, function()
        DeepWindows.waiting[addon] = nil
        ApplyAddonForOwners(addonSpecByName[addon])
    end)
    return true
end

ApplyState = function(state)
    if not state or not state.active then return false, "disabled" end
    if NS.IsCombatLocked() then return DeferApply(state, "apply") end

    local applied, waiting, failed = 0, 0, 0
    for index = 1, #addonSpecs do
        local spec = addonSpecs[index]
        if spec.relevant() then
            if NS.Client.IsAddOnLoaded(spec.addon) or spec.ready() then
                local finished, result, reason = Kit.Isolate(spec.apply, state)
                if not finished then
                    failed = failed + 1
                elseif result and reason == "waiting" then
                    waiting = waiting + 1
                elseif result then
                    applied = applied + 1
                else
                    failed = failed + 1
                end
            elseif ScheduleAddon(spec.addon) then
                waiting = waiting + 1
            else
                failed = failed + 1
            end
        end
    end

    if applied == 0 and waiting > 0 and failed == 0 then return true, "waiting" end
    if applied == 0 and failed > 0 then return false, "missing" end
    if waiting > 0 or failed > 0 then return true, "partial" end
    return true, "applied"
end

-- Hides only warband card surfaces this owner installed and still owns.
local function HideWarbandCards(state)
    for card, surface in pairs(state.cardSurfaces) do
        local record = DeepWindows.warbandSurfaces[card]
        if NS.Registry.GetSurface(card) == surface and record and record.surface == surface
            and record.owner == state.owner and surface.spec == WARBAND_CARD_SPEC then
            NS.Surface.SetVisible(card, false)
            record.owner = nil
        end
    end
end

local function DisableNow(state)
    if not state then return true end
    state.active = false
    Kit.CancelDeferred(state)
    if state.toolsAttached then NS.ProfessionTools.Hide() end
    SetQuestText(state, false)
    NS.ControlSkin.DisableOwner(state.owner)
    NS.IconSkin.DisableOwner(state.owner)
    NS.WindowActionSkin.DisableOwner(state.owner)
    HideWarbandCards(state)
    for target in pairs(state.surfaces) do NS.Surface.SetVisible(target, false) end
    Kit.HidePortraitBezels(state.owner)
    NS.Cosmetics.RestoreOwner(state.owner)
    Owners.Forget(state)
    return true
end

function DeepWindows.Apply(parentOwner)
    local state = Owners.State(parentOwner)
    Kit.CancelDeferred(state)
    state.active = true
    if NS.IsCombatLocked() then return DeferApply(state, "apply") end
    return ApplyState(state)
end

-- In combat the disable runs once afterwards while the owner stays disabled.
function DeepWindows.Disable(parentOwner)
    local state = DeepWindows.owners[parentOwner or DEFAULT_OWNER]
    if not state then return true end
    return Owners.DisableOrDefer(state, DisableNow)
end

-- Private to DeepWindowsProfessions.lua, which loads next and takes it off
-- NS again, so no other addon can add a window family.
NS.DeepWindowsShared = {
    CategoryEnabled = CategoryEnabled,
    CanCreateRegions = CanCreateRegions,
    ForActiveOwners = ForActiveOwners,
    HookMixin = HookMixin,
    AddAddonSpec = AddAddonSpec,
    RunOrDefer = Owners.RunOrDefer,
}

return DeepWindows
