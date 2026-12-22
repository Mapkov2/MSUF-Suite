local _, NS = ...

-- The Great Vault and the item-service windows of MajorWindows.lua (see its
-- header for the verified sources): Blizzard_WeeklyRewards,
-- Blizzard_ItemSocketingUI, Blizzard_ItemInteractionUI and
-- Blizzard_ItemUpgradeUI. Each skinner joins MajorWindows' groupSkinners.
local Shared = NS.MajorWindowsShared
NS.MajorWindowsShared = nil

local Field = NS.Safety.Field
local Kit = NS.AdapterKit
local Path = Kit.Path
local Fade = Kit.Fade
local FadeFields = Kit.FadeFields
local Attach = Kit.Attach
local SkinControl = Kit.SkinControl
local SurfaceSpec = Kit.SurfaceSpec

local ApplyGeneric = Shared.ApplyGeneric
local FadeNineSlice = Shared.FadeNineSlice
local PANEL, CARD, CARD_ROW, POPUP = Shared.PANEL, Shared.CARD, Shared.CARD_ROW, Shared.POPUP
local BACKGROUND_AND_BORDER = Shared.BACKGROUND_AND_BORDER

local SHELL = SurfaceSpec("shell", 8, 0)
local SMALL_CARD = SurfaceSpec("card", 5, 0)
local SOCKET = SurfaceSpec("card", 5, 0, true)
local SLOT = SurfaceSpec("card", 5, 1, true)
local PREVIEW_POPUP = SurfaceSpec("popup", 6, 0)
local FOOTER = SurfaceSpec("navigation", 5, 0)
FOOTER.backgroundSurface = true

local PRIMARY_BUTTON = {
    role = "button", activeRole = "buttonPrimary",
    radius = 5, inset = 1, pillHeight = 24,
}
local VAULT_SELECT_BUTTON = {
    role = "button", activeRole = "buttonPrimary",
    radius = 5, inset = 1, pillHeight = 24,
    regions = { "Left", "Middle", "Right", "Background" },
}
local UPGRADE_DROPDOWN = {
    role = "button", radius = 5, inset = 1, pillHeight = 24,
    regions = { "Background" },
}

local GREAT_VAULT_MODE = {
    role = "shell", maxDepth = 10, maxNodes = 1200,
    allowImplicitProtected = true,
}

local GREAT_VAULT_ART = { "Background", "BorderShadow", "Divider1", "Divider2" }
local GREAT_VAULT_BORDER_ART = { "Border", "TopDecor" }
local GREAT_VAULT_HEADER_ART = { "HeaderDivider" }
local VAULT_WARNING_ART = { "ExtraBG" }
local SOCKET_FILIGREE = { "LeftFiligree", "RightFiligree" }
local ITEM_INTERACTION_FOOTER_ART = { "BlackBorder", "ButtonBorder", "ButtonBottomBorder" }
local VAULT_TYPE_FRAMES = { "RaidFrame", "MythicFrame", "PVPFrame", "WorldFrame" }
local ITEM_SERVICE_SHELL_ART = { "Bg", "TopTileStreaks", "Portrait", "portrait" }
local ITEM_SOCKETING_ART = {
    "ParchmentFrame-Top", "ParchmentFrame-Bottom",
    "ParchmentFrame-Left", "ParchmentFrame-Right",
    "SocketFrame-Left", "SocketFrame-Right",
    "ButtonFrame-Left", "ButtonFrame-Right", "ButtonBorder-Mid",
    "GoldBorder-BottomRight", "GoldBorder-BottomLeft",
    "GoldBorder-TopRight", "GoldBorder-TopLeft",
    "GoldBorder-Left", "GoldBorder-Right",
    "GoldBorder-Top", "GoldBorder-Bottom",
    "BackgroundColor", "BackgroundHighlight",
    "BorderShadow-TopLeftCorner", "BorderShadow-TopRightCorner",
    "BorderShadow-BottomLeftCorner", "BorderShadow-BottomRightCorner",
    "BorderShadow-Top", "BorderShadow-Left",
    "BorderShadow-Bottom", "BorderShadow-Right",
    "BottomLeftNub", "BottomRightNub",
    "MiddleLeftNub", "MiddleRightNub",
    "TopLeftNub", "TopRightNub",
}
local ITEM_UPGRADE_ART = {
    "BottomBG", "BottomBGShadow", "TopBG", "IdleGlow", "MicaFleckSheen",
}
local ITEM_UPGRADE_PREVIEWS = {
    "LeftItemPreviewFrame", "RightItemPreviewFrame", "ItemHoverPreviewFrame",
}

local function SkinGreatVault(root, state)
    local applied, reason = ApplyGeneric(root, state.owner, GREAT_VAULT_MODE)
    if not applied then return false, reason end

    FadeFields(state, root, GREAT_VAULT_ART)
    FadeFields(state, Field(root, "BorderContainer"), GREAT_VAULT_BORDER_ART)
    FadeFields(state, Field(root, "HeaderFrame"), GREAT_VAULT_HEADER_ART)

    for index = 1, #VAULT_TYPE_FRAMES do
        local typeFrame = Field(root, VAULT_TYPE_FRAMES[index])
        if typeFrame then
            Attach(state, typeFrame, PANEL)
            FadeFields(state, typeFrame, BACKGROUND_AND_BORDER)
        end
    end

    -- WeeklyRewardsMixin creates every selectable activity during OnLoad and
    -- exposes the stable list as Activities. Preserve completion icons,
    -- reward effects and item icons; replace only each card's base chrome.
    local activities = Field(root, "Activities")
    if type(activities) == "table" then
        for index = 1, #activities do
            local activity = activities[index]
            if activity then
                Attach(state, activity, CARD_ROW)
                FadeFields(state, activity, BACKGROUND_AND_BORDER)
            end
        end
    end

    SkinControl(state, Field(root, "SelectRewardButton"), VAULT_SELECT_BUTTON)

    local warning = _G.WeeklyRewardExpirationWarningDialog
    if warning then
        Attach(state, warning, POPUP)
        FadeNineSlice(state, warning)
        FadeFields(state, warning, VAULT_WARNING_ART)
    end
    return true, "applied"
end

local function SkinExactItemServiceShell(root, state)
    if Attach(state, root, SHELL) then
        NS.WindowControls.Attach(root, state.owner)
    end
    FadeNineSlice(state, root)
    FadeFields(state, root, ITEM_SERVICE_SHELL_ART)
    Fade(state, Path(root, "PortraitContainer", "portrait"))
    Fade(state, Path(root, "PortraitContainer", "Portrait"))
end

local function SkinItemSocketing(root, state)
    SkinExactItemServiceShell(root, state)

    -- These exact fields are the parchment, gold frame, shadow and rivet
    -- layers around Blizzard's socket data. The socket Background, Icon,
    -- brackets, Shine and interaction textures remain native and visible.
    FadeFields(state, root, ITEM_SOCKETING_ART)

    local description = _G.ItemSocketingDescription
    Attach(state, description, PANEL)
    FadeNineSlice(state, description)

    local container = Field(root, "SocketingContainer")
    local sockets = Field(container, "SocketFrames")
    if type(sockets) == "table" then
        for index = 1, #sockets do
            local socket = sockets[index]
            if socket then
                Attach(state, socket, SOCKET)
                FadeFields(state, socket, SOCKET_FILIGREE)
            end
        end
    end
    SkinControl(state, Field(container, "ApplySocketsButton"), PRIMARY_BUTTON)
    return true, "applied"
end

local function SkinItemInteraction(root, state)
    SkinExactItemServiceShell(root, state)

    -- Background is the Blizzard-selected interaction texture kit. Keep it,
    -- along with conversion borders and celebration layers, as native state.
    local footer = Field(root, "ButtonFrame")
    Attach(state, footer, FOOTER)
    FadeFields(state, footer, ITEM_INTERACTION_FOOTER_ART)
    Kit.FadeNativeTextures(state, Field(footer, "MoneyFrameEdge"))
    SkinControl(state, Field(footer, "ActionButton"), PRIMARY_BUTTON)

    -- The slot surface is cosmetic only. Icon/GlowOverlay and all conversion
    -- input/output borders, arrows, flashes and texture-kit states stay native.
    Attach(state, Field(root, "ItemSlot"), SLOT)
    return true, "applied"
end

local function SkinItemUpgrade(root, state)
    SkinExactItemServiceShell(root, state)

    -- Suppress only the static panel ornament. BottomPanel_Flash, Ring,
    -- tooltip glow pieces, arrows and button glow remain Blizzard-owned so the
    -- complete upgrade-success and interaction feedback is preserved.
    FadeFields(state, root, ITEM_UPGRADE_ART)

    local itemButton = Field(root, "UpgradeItemButton")
    Attach(state, itemButton, SLOT)
    -- ButtonFrame is static slot ornament. IconBorder remains native because
    -- SetItemButtonQuality updates it whenever the selected item/target quality
    -- changes; no addon lifecycle hook is needed to preserve that state.
    Fade(state, Field(itemButton, "ButtonFrame"))

    for index = 1, #ITEM_UPGRADE_PREVIEWS do
        local key = ITEM_UPGRADE_PREVIEWS[index]
        local preview = Field(root, key)
        Attach(state, preview, key == "ItemHoverPreviewFrame" and PREVIEW_POPUP or CARD)
        -- ItemUpgradePreviewTemplate also owns GlowNineSlice; fading only the
        -- inherited NineSlice keeps that success effect intact.
        FadeNineSlice(state, preview)
    end

    local cost = Field(root, "UpgradeCostFrame")
    Attach(state, cost, SMALL_CARD)
    Fade(state, Field(cost, "BGTex"))
    Kit.FadeNativeTextures(state, Field(root, "PlayerCurrenciesBorder"))
    SkinControl(state, Field(root, "UpgradeButton"), PRIMARY_BUTTON)
    SkinControl(state, Path(root, "ItemInfo", "Dropdown"), UPGRADE_DROPDOWN)
    return true, "applied"
end

local groupSkinners = Shared.groupSkinners
groupSkinners["great-vault"] = SkinGreatVault
groupSkinners["item-socketing"] = SkinItemSocketing
groupSkinners["item-interaction"] = SkinItemInteraction
groupSkinners["item-upgrade"] = SkinItemUpgrade

local Safety = NS.Safety
local Read = Safety.Read
local Call = Safety.Call
local MajorWindows = NS.MajorWindows
local PVP_BONUS_BUTTONS = Shared.PVP_BONUS_BUTTONS
local PVP_RATED_BUTTONS = Shared.PVP_RATED_BUTTONS
local PVP_TRAINING_BUTTONS = Shared.PVP_TRAINING_BUTTONS
local CategoryEnabled = Shared.CategoryEnabled

local FLAT_CLAIM = "major-windows:pvp-flat"
local PVP_ROLE_KEYS = { "TankIcon", "HealerIcon", "DPSIcon" }
local PVP_FLAT_ART = { "NormalTexture", "SelectedTexture" }
local PVP_FLAT_CARD = {
    role = "card", activeRole = "navigationActive", activeEdge = true,
    useControlShape = true, radius = 6, inset = 2, pillHeight = 54,
    listItem = false, regions = { "Bg", "HighlightTexture" },
}
local PVP_SPECIFIC_ROW = {
    role = "card", activeRole = "navigationActive", activeEdge = true,
    useControlShape = true, radius = 4, inset = 1, pillHeight = 40,
    listItem = false, regions = { "Bg", "HighlightTexture" },
}
local PVP_ROLE_CHECK_SPEC = {
    role = "button", useControlShape = true, radius = 3, inset = 6,
    interactive = false, allowImplicitProtected = true,
}

local pvpSelectionHooked = false
local pvpInstanceHooks = Kit.WeakSet()

local function FlatButtonsEnabled()
    local theme = NS.DB and NS.DB.theme
    return theme == nil or theme.flatBlizzardButtons ~= false
end

local function Global(name)
    return Field(_G, name)
end

local function ResolvePVPFrames()
    local queue = Global("PVPQueueFrame")
    return Global("HonorFrame") or Field(queue, "HonorFrame"),
        Global("ConquestFrame") or Field(queue, "ConquestFrame"),
        Global("TrainingGroundsFrame") or Field(queue, "TrainingGroundsFrame")
end

local function IsButtonEnabled(button)
    return Read(button, "IsEnabled") ~= false
end

local function IsBonusSelected(bonus, button)
    return IsButtonEnabled(button) and Field(bonus, "selectedButton") == button
end

local function IsRatedSelected(conquest, button)
    return IsButtonEnabled(button) and Field(conquest, "selectedButton") == button
end

local function IsTrainingSelected(list, button)
    if not IsButtonEnabled(button) then return false end
    local selected = Read(button, "IsSelected")
    if type(selected) == "boolean" then return selected end
    local option = Field(button, "queueOption")
    return option ~= nil and Safety.Public(option) and Field(list, "selectedQueueOption") == option
end

local function IsSpecificRowSelected(honorBox, trainingSpecific, row)
    local bgID = Field(row, "bgID")
    if bgID ~= nil and Safety.Public(bgID) then
        local selectedID = Field(honorBox, "selectionID")
        return selectedID ~= nil and Safety.Public(selectedID) and selectedID == bgID
    end
    local elementData = Field(row, "elementData")
    local dungeonID = Field(elementData, "lfgDungeonID")
    if dungeonID ~= nil and Safety.Public(dungeonID) then
        local selectedOption = Read(trainingSpecific, "GetSelectedQueueOption")
        return selectedOption ~= nil and Safety.Public(selectedOption) and selectedOption == dungeonID
    end
    return false
end

local function TrackFlatRegion(state, region, hide)
    if not region or not Safety.Public(region) then return false end
    if hide then
        if NS.Cosmetics.FadeDecoration(region, state.owner, FLAT_CLAIM) then
            state.pvpFlatArt = state.pvpFlatArt or Kit.WeakSet()
            state.pvpFlatArt[region] = true
            return true
        end
    elseif state.pvpFlatArt and state.pvpFlatArt[region] then
        NS.Cosmetics.ReleaseDecoration(region, state.owner, FLAT_CLAIM)
        state.pvpFlatArt[region] = nil
        return true
    end
    return false
end

local function TrackFlatButtonArt(state, button, regions, hide)
    local changed = false
    for index = 1, #regions do
        local key = regions[index]
        local region = Field(button, key)
        if not region and key == "NormalTexture" then region = Call(button, "GetNormalTexture") end
        changed = TrackFlatRegion(state, region, hide) or changed
    end
    return changed
end

local function ReleaseFlatControl(state, button, regions)
    local released = TrackFlatButtonArt(state, button, regions, false)
    if NS.ControlSkin.IsApplied(button) then NS.ControlSkin.Disable(button) end
    if released then NS.Surface.SetActive(button, false) end
end

local function SkinOnePVPActivity(state, button, flat, selected)
    if not button then return end
    if flat then
        SkinControl(state, button, PVP_FLAT_CARD)
        TrackFlatButtonArt(state, button, PVP_FLAT_ART, true)
        NS.Surface.SetActive(button, selected == true)
    else
        ReleaseFlatControl(state, button, PVP_FLAT_ART)
    end
end

local OnPVPSelectionChanged
local PVP_SPECIFIC_ART = { "SelectedTexture" }

local function SkinSpecificRow(state, row, honorBox, trainingSpecific, flat)
    if not row or not Safety.Public(row) then return end
    if flat then
        SkinControl(state, row, PVP_SPECIFIC_ROW)
        TrackFlatRegion(state, Field(row, "SelectedTexture"), true)
        NS.Surface.SetActive(row, IsSpecificRowSelected(honorBox, trainingSpecific, row))
        if trainingSpecific and not pvpInstanceHooks[row] then
            pvpInstanceHooks[row] = Kit.HookFunction(row, "SetSelected", OnPVPSelectionChanged)
        end
    else
        ReleaseFlatControl(state, row, PVP_SPECIFIC_ART)
    end
end

local walkState, walkHonorBox, walkTrainingSpecific, walkFlat
local function VisitSpecificRow(row)
    SkinSpecificRow(walkState, row, walkHonorBox, walkTrainingSpecific, walkFlat)
end

local function WalkSpecificBox(state, scrollBox, honorBox, trainingSpecific, flat)
    if not scrollBox then return end
    local pState, pHonor, pTraining, pFlat = walkState, walkHonorBox, walkTrainingSpecific, walkFlat
    walkState, walkHonorBox, walkTrainingSpecific, walkFlat = state, honorBox, trainingSpecific, flat
    Kit.ForEachRow(scrollBox, VisitSpecificRow)
    walkState, walkHonorBox, walkTrainingSpecific, walkFlat = pState, pHonor, pTraining, pFlat
end

local function OnSpecificRowInitialized(state, row)
    if not state or not state.active or not FlatButtonsEnabled() then return end
    if NS.IsCombatLocked() then return MajorWindows.RefreshPVPButtons() end
    if not CategoryEnabled("group") then return end
    local honor, _, training = ResolvePVPFrames()
    SkinSpecificRow(state, row, Field(honor, "SpecificScrollBox"), Field(training, "SpecificTrainingGroundList"), true)
end

local function RegisterSpecificBox(state, box)
    if not box then return end
    state.pvpScrollBoxes = state.pvpScrollBoxes or Kit.WeakSet()
    if state.pvpScrollBoxes[box] then return end
    local event = Kit.RegisterRowCallback(box, OnSpecificRowInitialized, state)
    if event then state.pvpScrollBoxes[box] = event end
end

local function SyncSpecificScrollBoxes(state, honor, training, flat)
    local honorBox = Field(honor, "SpecificScrollBox")
    local trainingSpecific = Field(training, "SpecificTrainingGroundList")
    local trainingBox = Field(trainingSpecific, "ScrollBox")
    if flat and Global("ScrollBoxListMixin") then
        RegisterSpecificBox(state, honorBox)
        RegisterSpecificBox(state, trainingBox)
    elseif not flat and state.pvpScrollBoxes then
        for box, event in pairs(state.pvpScrollBoxes) do
            Kit.UnregisterRowCallback(box, event, state)
            state.pvpScrollBoxes[box] = nil
        end
    end
    WalkSpecificBox(state, honorBox, honorBox, nil, flat)
    WalkSpecificBox(state, trainingBox, nil, trainingSpecific, flat)
end

local function SkinPVPRoleChecks(state, panel)
    local roleList = Field(panel, "RoleList")
    if not roleList then return end
    for index = 1, #PVP_ROLE_KEYS do
        local check = Field(Field(roleList, PVP_ROLE_KEYS[index]), "checkButton")
        if check then
            Attach(state, check, PVP_ROLE_CHECK_SPEC)
            Fade(state, Call(check, "GetNormalTexture"))
            Fade(state, Call(check, "GetPushedTexture"))
        end
    end
end

local syncHonorBox, syncTrainingSpecific
local function SyncSpecificSelectionRow(row)
    if row and Safety.Public(row) then
        NS.Surface.SetActive(row, IsSpecificRowSelected(syncHonorBox, syncTrainingSpecific, row))
    end
end

local function SyncPVPSelection()
    if MajorWindows.activeOwnerCount == 0 or not FlatButtonsEnabled() then return end
    -- The native marker is hidden, so a choice made in combat needs the pass after it.
    if NS.IsCombatLocked() then return MajorWindows.RefreshPVPButtons() end
    if not CategoryEnabled("group") then return end
    local honor, conquest, training = ResolvePVPFrames()
    local bonus = Field(honor, "BonusFrame")
    for index = 1, #PVP_BONUS_BUTTONS do
        local button = Field(bonus, PVP_BONUS_BUTTONS[index])
        if button then NS.Surface.SetActive(button, IsBonusSelected(bonus, button)) end
    end
    for index = 1, #PVP_RATED_BUTTONS do
        local button = Field(conquest, PVP_RATED_BUTTONS[index])
        if button then NS.Surface.SetActive(button, IsRatedSelected(conquest, button)) end
    end
    local trainingBonus = Field(training, "BonusTrainingGroundList")
    for index = 1, #PVP_TRAINING_BUTTONS do
        local button = Field(trainingBonus, PVP_TRAINING_BUTTONS[index])
        if button then NS.Surface.SetActive(button, IsTrainingSelected(trainingBonus, button)) end
    end
    syncHonorBox, syncTrainingSpecific = Field(honor, "SpecificScrollBox"), nil
    if syncHonorBox then Kit.ForEachRow(syncHonorBox, SyncSpecificSelectionRow) end
    syncHonorBox, syncTrainingSpecific = nil, Field(training, "SpecificTrainingGroundList")
    local trainingBox = Field(syncTrainingSpecific, "ScrollBox")
    if trainingBox then Kit.ForEachRow(trainingBox, SyncSpecificSelectionRow) end
    syncHonorBox, syncTrainingSpecific = nil, nil
end

OnPVPSelectionChanged = Safety.Isolated(SyncPVPSelection)

local function InstallPVPSelectionHooks(trainingBonus)
    if not pvpSelectionHooked then
        pvpSelectionHooked = true
        Kit.HookGlobal("HonorFrameBonusFrame_Update", OnPVPSelectionChanged)
        Kit.HookGlobal("HonorFrameBonusFrame_SelectButton", OnPVPSelectionChanged)
        Kit.HookGlobal("HonorFrameBonusFrame_SetButtonState", OnPVPSelectionChanged)
        Kit.HookGlobal("HonorFrameSpecificList_Update", OnPVPSelectionChanged)
        Kit.HookGlobal("HonorFrameSpecificBattlegroundButton_OnClick", OnPVPSelectionChanged)
        Kit.HookGlobal("ConquestFrame_SelectButton", OnPVPSelectionChanged)
        Kit.HookGlobal("ConquestFrame_Update", OnPVPSelectionChanged)
    end
    if trainingBonus and not pvpInstanceHooks[trainingBonus] then
        local a = Kit.HookFunction(trainingBonus, "SetSelectedQueueOption", OnPVPSelectionChanged)
        local b = Kit.HookFunction(trainingBonus, "Refresh", OnPVPSelectionChanged)
        pvpInstanceHooks[trainingBonus] = a or b
    end
    for index = 1, #PVP_TRAINING_BUTTONS do
        local button = Field(trainingBonus, PVP_TRAINING_BUTTONS[index])
        if button and not pvpInstanceHooks[button] then
            local a = Kit.HookFunction(button, "RefreshSelectedHighlight", OnPVPSelectionChanged)
            local b = Kit.HookFunction(button, "SetButtonState", OnPVPSelectionChanged)
            pvpInstanceHooks[button] = a or b
        end
    end
end

function MajorWindows.SkinPVPButtons(state, honor, conquest, training)
    local flat = FlatButtonsEnabled()
    local bonus = Field(honor, "BonusFrame")
    for index = 1, #PVP_BONUS_BUTTONS do
        local button = Field(bonus, PVP_BONUS_BUTTONS[index])
        SkinOnePVPActivity(state, button, flat, flat and IsBonusSelected(bonus, button))
    end
    for index = 1, #PVP_RATED_BUTTONS do
        local button = Field(conquest, PVP_RATED_BUTTONS[index])
        SkinOnePVPActivity(state, button, flat, flat and IsRatedSelected(conquest, button))
    end
    local trainingBonus = Field(training, "BonusTrainingGroundList")
    for index = 1, #PVP_TRAINING_BUTTONS do
        local button = Field(trainingBonus, PVP_TRAINING_BUTTONS[index])
        SkinOnePVPActivity(state, button, flat, flat and IsTrainingSelected(trainingBonus, button))
    end
    SyncSpecificScrollBoxes(state, honor, training, flat)
    SkinPVPRoleChecks(state, honor)
    SkinPVPRoleChecks(state, conquest)
    SkinPVPRoleChecks(state, training)
    if flat then InstallPVPSelectionHooks(trainingBonus) end
end

function MajorWindows.RefreshPVPButtons()
    if MajorWindows.activeOwnerCount == 0 or not CategoryEnabled("group") then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("major-windows:pvp-buttons", MajorWindows.RefreshPVPButtons)
        return
    end
    local honor, conquest, training = ResolvePVPFrames()
    if not honor and not conquest and not training then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then MajorWindows.SkinPVPButtons(state, honor, conquest, training) end
    end
end

function MajorWindows.DisablePVPButtons(state)
    if not state then return end
    local scrollBoxes = state.pvpScrollBoxes
    if scrollBoxes then
        for box, event in pairs(scrollBoxes) do
            Kit.UnregisterRowCallback(box, event, state)
            scrollBoxes[box] = nil
        end
    end
    local regions = state.pvpFlatArt
    if not regions then return end
    for region in pairs(regions) do
        NS.Cosmetics.ReleaseDecoration(region, state.owner, FLAT_CLAIM)
        regions[region] = nil
    end
end
