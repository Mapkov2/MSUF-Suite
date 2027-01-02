local _, NS = ...

-- GenericWindows node skinning (see GenericWindows.lua): the surface specs,
-- the button families, inputs, glyph and icon buttons, scrollbars, panels and
-- SkinNode, which a frame pass of GenericWindowsFrames.lua calls per node.
local Shared = NS.GenericWindowsShared

local Safety = NS.Safety
local Field = Safety.Field
local Call = Safety.Call
local Kit = NS.AdapterKit

local OwnerState = Shared.OwnerState
local CanSkin = Shared.CanSkin
local ObjectName = Shared.ObjectName
local CountControl = Shared.CountControl
local Attach = Shared.Attach
local Fade = Shared.Fade
local FadeFields = Shared.FadeFields
local HasTranslucentFrameChrome = Shared.HasTranslucentFrameChrome
local HasDialogBorderChrome = Shared.HasDialogBorderChrome
local HasChrome = Shared.HasChrome
local FadeDialogBorderChrome = Shared.FadeDialogBorderChrome
local FadeChrome = Shared.FadeChrome
local FadeAtlasRegions = Shared.FadeAtlasRegions
local EnsureThemeListener = Shared.EnsureThemeListener
local GlyphColor, WatchGlyph = Shared.GlyphColor, Shared.WatchGlyph

local nativeArtButtons = Kit.WeakSet()

local separatorFields = {
    "Divider", "Divider1", "Divider2", "HorizontalDivider", "VerticalDivider",
    "Separator", "Separator1", "Separator2", "DividingLine", "TitleDivider",
    "TopDivider", "BottomDivider", "LeftDivider", "RightDivider",
    "TextToSpeechFrameSeparator",
}

-- Blizzard_SettingsPanel.xml: anonymous overlay anchored at TOPLEFT behind
-- the Game/AddOns tabs and category column.
local anonymousChromeAtlases = {
    ["Options_InnerFrame"] = true,
}
local matchBackground = { ["groupfinder-background"] = true }
local matchContentAtlases = {
    ["UI-Character-Info-Stat-BG"] = true, ["UI-Character-Info-ScrollLine"] = true,
    ["UI-Character-Info-Stat-StoneBG3"] = true,
}

local menuBackgroundAtlases = {
    ["common-dropdown-bg"] = true,
    ["common-dropdown-c-bg"] = true,
}

local panelNameTokens = {
    "Inset", "Panel", "Container", "Content", "Header", "Footer",
    "Dialog", "Popup", "Pane", "Page", "List", "Body", "Section",
}

local itemIconNameTokens = {
    "Item", "Reward", "Loot", "Attachment", "Merchant",
}

local staticPopupButtonArt = {
    GetNormalTexture = "interface\\buttons\\ui-dialogbox-button-up",
    GetPushedTexture = "interface\\buttons\\ui-dialogbox-button-down",
    GetDisabledTexture = "interface\\buttons\\ui-dialogbox-button-disabled",
    GetHighlightTexture = "interface\\buttons\\ui-dialogbox-button-highlight",
}

local legacyPanelButtonArt = {
    GetNormalTexture = "interface\\buttons\\ui-panel-button-up",
    GetPushedTexture = "interface\\buttons\\ui-panel-button-down",
    GetDisabledTexture = "interface\\buttons\\ui-panel-button-disabled",
    GetHighlightTexture = "interface\\buttons\\ui-panel-button-highlight",
}

local texturePathGetters = { "GetTextureFilePath", "GetTexture" }

-- Surface keeps a reference to its spec and ControlSkin copies it, so every
-- spec here is shared and never changed. Index with allowImplicitProtected.
local function SpecPair(spec)
    local implicit, strict = {}, {}
    for key, value in pairs(spec) do
        implicit[key] = value
        strict[key] = value
    end
    implicit.allowImplicitProtected = true
    strict.allowImplicitProtected = false
    return { [true] = implicit, [false] = strict }
end

local childPanelSpecs = {
    popup = SpecPair({ role = "popup", radius = 6, inset = 0 }),
    navigation = SpecPair({ role = "navigation", radius = 6, inset = 0, backgroundSurface = true }),
    panel = SpecPair({ role = "panel", radius = 6, inset = 0 }),
    card = SpecPair({ role = "card", radius = 6, inset = 0 }),
}
local dialogParentSpecs = SpecPair({ role = "popup", radius = 8, inset = 0 })
local menuRowSpecs = SpecPair({
    role = "card", radius = 4, inset = 0, listItem = true, interactive = true,
})
local textButtonSpecs = SpecPair({
    role = "button", border = 0, fillVisible = false, interactive = true,
})
local iconButtonSpecs = SpecPair({
    role = "button", shape = "round", radius = 4, inset = 1, interactive = true,
})
local iconCheckSpecs = SpecPair({
    role = "button", shape = "round", radius = 4, inset = 1, interactive = false,
})
local glyphButtonSpecs = SpecPair({
    role = "button", useControlShape = true, pillHeight = 24, inset = 1,
})
local inputSpecs = SpecPair({
    role = "input", useControlShape = true, pillHeight = 28, inset = 1,
    nineSlices = { "NineSlice" },
})

local function ContainsNameToken(name, tokens)
    if name == "" then return false end
    for index = 1, #tokens do
        if name:find(tokens[index], 1, true) then return true end
    end
    return false
end

-- A tab's name ends in Tab, Tab<n> or TabButton<n>. TabardFrameAcceptButton
-- and a bank tab's purchase button only carry the word.
local function IsTab(button, name)
    return button.LeftActive ~= nil or button.MiddleActive ~= nil or button.RightActive ~= nil
        or name:find("Tab", 1, true) ~= nil and (name:find("Tab%d*$") or name:find("TabButton%d*$")) ~= nil
end

local function IsMinimalTab(button)
    -- MinimalTabTemplate instances declared with parentKey are anonymous, so
    -- their GetName() cannot identify them. These exact atlas key-values plus
    -- SelectableButtonMixin:IsSelected form the stable native contract.
    return button.Left ~= nil and button.Middle ~= nil and button.Right ~= nil
        and type(button.selectedLeftTexture) == "string"
        and type(button.selectedMiddleTexture) == "string"
        and type(button.selectedRightTexture) == "string"
        and Safety.ReadableMethod(button, "IsSelected") ~= nil
end

local function HasThreeSlice(button)
    return button.Left ~= nil and button.Center ~= nil and button.Right ~= nil
end

local function HasPanelButtonSlices(button)
    return button.Left ~= nil and button.Middle ~= nil and button.Right ~= nil
end

-- Every button node compares its state textures against two art sets, and
-- pooled buttons share a few files: each distinct path is normalized once.
-- The cache is dropped when it reaches NORMALIZED_PATH_LIMIT paths.
local NORMALIZED_PATH_LIMIT = 512
local normalizedPaths, normalizedCount = {}, 0

local function NormalizedPath(value)
    local path = normalizedPaths[value]
    if path then return path end
    if normalizedCount >= NORMALIZED_PATH_LIMIT then
        normalizedPaths, normalizedCount = {}, 0
    end
    path = value:gsub("/", "\\"):lower():gsub("%.blp$", ""):gsub("%.tga$", "")
    normalizedPaths[value] = path
    normalizedCount = normalizedCount + 1
    return path
end

local function TexturePath(texture)
    if not Safety.Public(texture) or type(texture) ~= "table" then return nil end
    for index = 1, #texturePathGetters do
        local value = Safety.Read(texture, texturePathGetters[index])
        if type(value) == "string" then return NormalizedPath(value) end
    end
    return nil
end

local function IsNativeArtButton(button)
    if nativeArtButtons[button] then return true end
    local normal = TexturePath(Call(button, "GetNormalTexture"))
    local art
    if normal == staticPopupButtonArt.GetNormalTexture then art = staticPopupButtonArt
    elseif normal == legacyPanelButtonArt.GetNormalTexture then art = legacyPanelButtonArt
    else return false end
    if TexturePath(Call(button, "GetPushedTexture")) ~= art.GetPushedTexture
        or TexturePath(Call(button, "GetHighlightTexture")) ~= art.GetHighlightTexture then return false end
    -- Both native templates allow an absent disabled texture.
    local disabled = Call(button, "GetDisabledTexture")
    if not Safety.Public(disabled) or disabled and TexturePath(disabled) ~= art.GetDisabledTexture then return false end
    nativeArtButtons[button] = true
    return true
end

local function IsDropdown(button, _, known)
    if known ~= nil then return known end
    return NS.Checkmarks.IsDropdown(button) == true
end

local function IsDropdownStepperButton(button)
    local normalAtlas = Field(button, "normalAtlas")
    if normalAtlas ~= "common-dropdown-icon-next"
        and normalAtlas ~= "common-dropdown-icon-back" then
        return false
    end
    local parent = Safety.Read(button, "GetParent")
    return parent ~= nil and (Field(parent, "IncrementButton") == button
        or Field(parent, "DecrementButton") == button)
end

-- Button families in detection order. The first family that matches owns the
-- button; ControlSkin[apply] then replaces its interactive state textures.
local buttonFamilies = {
    {
        -- Verified close/minimize/... window actions.
        matches = function(button)
            return NS.Checkmarks.GetWindowAction(button) ~= nil
        end,
        apply = "ApplyButton",
        specs = glyphButtonSpecs,
    },
    {
        -- StaticPopup/Dialog and a few legacy panel templates do not inherit
        -- UIPanelButtonTemplate and use one full native normal texture.
        -- Replace their states reversibly, then suppress only verified art.
        matches = IsNativeArtButton,
        apply = "ApplyButton",
        specs = SpecPair({
            role = "button", activeRole = "buttonPrimary",
            useControlShape = true, pillHeight = 20, inset = 1,
        }),
        fadeNativeNormal = true,
    },
    {
        matches = IsDropdown,
        apply = "ApplyButton",
        specs = SpecPair({
            role = "button", activeRole = "buttonPrimary",
            useControlShape = true, pillHeight = 28, inset = 1,
            regions = { "Background" },
        }),
    },
    {
        -- DropdownWithSteppersTemplate uses two anonymous icon buttons. Their
        -- native Background is cosmetic, while Icon carries the semantic
        -- previous/next arrow and must remain under Blizzard's state mixin.
        matches = IsDropdownStepperButton,
        apply = "ApplyButton",
        specs = SpecPair({
            role = "button", activeRole = "buttonPrimary",
            useControlShape = false, shape = "continuous", radius = 4, inset = 1,
            regions = { "Background" },
        }),
    },
    {
        matches = IsMinimalTab,
        apply = "ApplyMinimalTab",
        specs = SpecPair({
            role = "navigation", activeRole = "navigationActive", activeEdge = true,
            useControlShape = true, pillHeight = 28, inset = 1,
        }),
    },
    {
        matches = function(button, name)
            return IsTab(button, name)
                and (HasPanelButtonSlices(button) or Field(button, "LeftActive") ~= nil)
        end,
        apply = "ApplyTab",
        specs = SpecPair({
            role = "navigation", activeRole = "navigationActive", activeEdge = true,
            useControlShape = true, pillHeight = 28, inset = 1,
        }),
    },
    {
        matches = HasThreeSlice,
        apply = "ApplyThreeSliceButton",
        specs = SpecPair({
            role = "button", activeRole = "buttonPrimary",
            useControlShape = true, pillHeight = 32, inset = 2,
        }),
    },
    {
        matches = function(button)
            return HasPanelButtonSlices(button) or Field(button, "NineSlice") ~= nil
        end,
        apply = "ApplyButton",
        specs = SpecPair({
            role = "button", activeRole = "buttonPrimary",
            useControlShape = true, pillHeight = 28, inset = 1,
            nineSlices = { "NineSlice" },
        }),
    },
}

local function SkinButton(button, owner, metrics, name, dropdown)
    local allowImplicitProtected = metrics.allowImplicitProtected
    if not CanSkin(button, allowImplicitProtected) then return false end
    name = name or ObjectName(button)
    for index = 1, #buttonFamilies do
        local family = buttonFamilies[index]
        if family.matches(button, name, dropdown) then
            -- The two private specs never change. Native art and selection
            -- are still reconciled each pass, even for marked templates.
            if not family.fixed then
                NS.ControlSkin.MarkFixedButtonSpec(family.specs[false])
                NS.ControlSkin.MarkFixedButtonSpec(family.specs[true])
                family.fixed = true
            end
            -- An explicit field often also appears in the bounded traversal.
            if metrics.controlTargets[button] == family and NS.ControlSkin.GetOwner(button) == owner then return true end
            local nativeNormal = family.fadeNativeNormal and Call(button, "GetNormalTexture") or nil
            if not NS.ControlSkin[family.apply](button, owner, family.specs[allowImplicitProtected]) then
                return false
            end
            if nativeNormal then
                Fade(owner, nativeNormal)
                local flash = Field(button, "Flash")
                if type(flash) == "table" then NS.Cosmetics.Hide(flash, owner) end -- its pulse animates the alpha
            end
            CountControl(owner, button, metrics)
            metrics.controlTargets[button] = family
            return true
        end
    end
    return false
end

local function LooksLikeInput(editBox, name)
    return HasPanelButtonSlices(editBox)
        or Field(editBox, "NineSlice") ~= nil
        or name:find("Search", 1, true) ~= nil
        or name:find("Filter", 1, true) ~= nil
        or name:find("Input", 1, true) ~= nil
        or name:find("EditBox", 1, true) ~= nil
end

local function SkinInput(editBox, owner, metrics, name)
    if not LooksLikeInput(editBox, name or ObjectName(editBox))
        or not NS.ControlSkin.ApplySearchBox(editBox, owner, inputSpecs[metrics.allowImplicitProtected]) then
        return false
    end
    CountControl(owner, editBox, metrics)
    return true
end

local function LooksLikeScrollBar(frame, objectType, name)
    if frame.ScrollUpButton ~= nil or frame.ScrollDownButton ~= nil
        or (frame.Back ~= nil and frame.Forward ~= nil)
        or name ~= "" and name:find("ScrollBar", 1, true) ~= nil then
        return true
    end
    return objectType == "Slider" and Safety.Read(frame, "GetOrientation") == "VERTICAL"
end

local function LooksLikeScrollBox(frame, name)
    if type(frame.ForEachFrame) == "nil" or type(frame.RegisterCallback) == "nil" then return false end
    return Safety.ReadableMethod(frame, "RegisterCallback") ~= nil
        and Safety.ReadableMethod(frame, "ForEachFrame") ~= nil
        and (Safety.ReadableMethod(frame, "GetView") ~= nil or name:find("ScrollBox", 1, true) ~= nil)
end

local function GlyphForButton(button, hint)
    local name = hint or ObjectName(button)
    if name:find("Close", 1, true) then return "X" end
    if name:find("Minimize", 1, true) then return "-" end
    if name:find("Maximize", 1, true) then return "+" end
    if name:find("Previous", 1, true) or name:find("Prev", 1, true)
        or name:find("Back", 1, true) or name:find("Left", 1, true) then
        return "<"
    end
    if name:find("Next", 1, true) or name:find("Forward", 1, true)
        or name:find("Right", 1, true) then
        return ">"
    end
    return nil
end

local function ShowGlyph(button, owner, glyphText)
    local ownerState = OwnerState(owner)
    local glyph = ownerState.glyphs[button]
    if not glyph then
        glyph = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        glyph:SetPoint("CENTER", button, "CENTER")
        ownerState.glyphs[button] = glyph
    end
    local glyphRole = glyphText == "X" and "blizzardClose" or "accentBright"
    ownerState.glyphRoles[button] = glyphRole
    glyph:SetText(glyphText)
    glyph:SetTextColor(GlyphColor(button, glyphRole))
    glyph:Show()
    if glyphRole == "accentBright" then WatchGlyph(button) end
    EnsureThemeListener()
end

local function SkinGlyphButton(button, owner, metrics, glyphText)
    local allowImplicitProtected = metrics.allowImplicitProtected
    local verifiedAction = NS.Checkmarks.GetWindowAction(button)
    if not NS.ControlSkin.ApplyButton(button, owner, glyphButtonSpecs[allowImplicitProtected]) then
        return false
    end
    local ownerState = OwnerState(owner)
    if verifiedAction then
        local glyph = ownerState.glyphs[button]
        if glyph then glyph:Hide() end
        ownerState.glyphRoles[button] = nil
    else
        Fade(owner, Call(button, "GetNormalTexture"))
        ShowGlyph(button, owner, glyphText)
    end
    CountControl(owner, button, metrics)
    return true
end

local function SkinIconButtonBase(button, owner, metrics, hint)
    local objectType = Kit.ObjectType(button)
    local allowImplicitProtected = metrics.allowImplicitProtected
    if not button or not CanSkin(button, allowImplicitProtected)
        or (objectType ~= "Button" and objectType ~= "CheckButton") then
        return false
    end

    local glyphText = objectType == "Button" and GlyphForButton(button, hint) or nil
    if glyphText then
        return SkinGlyphButton(button, owner, metrics, glyphText)
    end

    -- Keep semantic textures for checkboxes and icon-only controls whose
    -- meaning cannot be reconstructed from a verified name.
    local specs = objectType == "Button" and iconButtonSpecs or iconCheckSpecs
    local attached = Attach(owner, button, specs[allowImplicitProtected], metrics)
    -- RingedMaskedButtonMixin uses the normal/pushed slots for the category,
    -- body type or alternate-form icon, independently of its selection ring.
    local maskedIcon = Field(button, "CircleMask") and Field(button, "Ring")
        and Safety.HasMethod(button, "SetIconAtlas")
    if attached and objectType == "CheckButton" and not maskedIcon then
        local normal, icon = Call(button, "GetNormalTexture"), Field(button, "Icon")
        if Safety.Public(normal) and Safety.Public(icon) and normal ~= icon then Fade(owner, normal) end
    end
    return attached
end

local function SkinScrollBar(scrollBar, owner, metrics)
    if not Safety.Public(scrollBar) or not scrollBar then return false end
    if metrics.scrollTargets[scrollBar] then return true end
    if not CanSkin(scrollBar, metrics.allowImplicitProtected) then return false end
    -- Only the exact current Blizzard scrollbar contracts opt in. The
    -- dedicated renderer preserves size, range, value, visibility, scripts,
    -- controllers and every native state atlas.
    if not NS.ScrollBarSkin.Apply(scrollBar, owner) then return false end
    metrics.scrollTargets[scrollBar] = true
    metrics.scrollBars = metrics.scrollBars + 1
    return true
end

local function SkinItemIconButton(button, owner, metrics, name)
    local icon = Field(button, "Icon") or Field(button, "icon") or Field(button, "IconTexture")
    local iconBorder = Field(button, "IconBorder") or Field(button, "iconBorder")
    if not icon or not iconBorder then return false end
    local hasQualityContract = type((Field(button, "SetItemButtonQuality"))) == "function"
        or ContainsNameToken(name, itemIconNameTokens)
    if not hasQualityContract then return false end
    return Kit.SkinItemIcon(button, owner, icon, iconBorder, metrics.allowImplicitProtected)
end

local function ChildPanelRole(name)
    if name:find("Popup", 1, true) or name:find("Dialog", 1, true)
        or name:find("Tutorial", 1, true) then
        return "popup"
    end
    if name:find("Header", 1, true) or name:find("Footer", 1, true) then
        return "navigation"
    end
    if name:find("Inset", 1, true) or name:find("Content", 1, true) then
        return "panel"
    end
    return "card"
end

local questPages = {
    QuestFrameRewardPanel = true, QuestFrameProgressPanel = true,
    QuestFrameDetailPanel = true, QuestFrameGreetingPanel = true,
}

local function IsQuestPage(frame)
    local name = ObjectName(frame)
    return questPages[name] and frame == Field(_G, name)
        and Safety.Read(frame, "GetParent") == Field(_G, "QuestFrame")
end

local function AttachChildSurface(owner, target, specs, metrics)
    -- Mainline/Forever QuestFramePanelTemplate pages are 384x512 layout
    -- containers inside a 338x496 shell. The shell supplies
    -- their background; a page surface would extend 46px right and 16px down.
    if IsQuestPage(target) then
        NS.Surface.SetVisible(target, false)
        return
    end
    if metrics.childSurfaces
        and Attach(owner, target, specs[metrics.allowImplicitProtected], metrics, NS.Surface.Ensure) then
        metrics.childSurfaceTargets[target] = true
        return true
    end
end

-- This frame is the visual border, not the dialog's behavior owner. Fade
-- only its native chrome and put the replacement surface on its parent,
-- preserving Blizzard's scripts, visibility and frame levels.
local function SkinDialogBorder(frame, owner, metrics)
    FadeDialogBorderChrome(owner, frame)
    local parent = Safety.Read(frame, "GetParent")
    if parent and not metrics.surfaceTargets[parent]
        and CanSkin(parent, metrics.allowImplicitProtected) then
        AttachChildSurface(owner, parent, dialogParentSpecs, metrics)
    end
end

-- Auctionator 360 uses anonymous InsetFrameTemplate panels inside the
-- auction house. Check the actual background and border before fading either.
local function IsAuctionInset(frame, bg)
    local slice = frame.NineSlice
    if not Safety.Public(slice) or not slice then return false end
    local house = Field(_G, "AuctionHouseFrame")
    if not Safety.Public(house) or not house or Kit.ObjectType(bg) ~= "Texture" then return false end
    local atlas = Safety.Read(bg, "GetAtlas")
    return (atlas == "auctionhouse-background-index" or atlas == "auctionhouse-background-sell-right")
        and Kit.ParentIs(bg, frame) and Kit.ParentIs(slice, frame) and Kit.IsDescendantOf(frame, house, 6)
end

local function SkinPanel(frame, owner, metrics, name)
    if name == "" then
        local layout, bg = frame.layoutType, frame.Bg
        if not Safety.Public(layout) or not Safety.Public(bg) then return false end
        if layout ~= "Dialog" and bg == nil then return false end
        if layout == "InsetFrameTemplate" and IsAuctionInset(frame, bg) then
            if AttachChildSurface(owner, frame, childPanelSpecs.panel, metrics) then FadeChrome(frame, owner) end
            return true
        end
    end
    if HasDialogBorderChrome(frame) then
        SkinDialogBorder(frame, owner, metrics)
        return true
    end
    local translucentFrame = HasTranslucentFrameChrome(frame)
    if (not translucentFrame and not ContainsNameToken(name, panelNameTokens))
        or not HasChrome(frame) then
        return false
    end

    local role = translucentFrame and "popup" or ChildPanelRole(name)
    AttachChildSurface(owner, frame, childPanelSpecs[role], metrics)
    FadeChrome(frame, owner)

    -- ProfessionsGuildListingTemplate is the one anonymous concrete child of
    -- this family in Retail. Its TooltipBackdrop Container has no global name,
    -- so handle that exact inherited member while the family contract is known.
    local container = translucentFrame and Field(frame, "Container") or nil
    if container and CanSkin(container, metrics.allowImplicitProtected)
        and HasChrome(container) then
        AttachChildSurface(owner, container, childPanelSpecs.panel, metrics)
        FadeChrome(container, owner)
    end
    return true
end

-- Pooled category dividers use the button template but have no hover or selection states.
function Shared.IsSpacer(frame)
    local flag = Field(frame, "isSpacer")
    return Safety.Public(flag) and flag == true
end

local function SkinUnknownButton(frame, owner, metrics, name, objectType)
    if Shared.IsSpacer(frame) then return end
    local iconName = name:find("Close", 1, true) or name:find("Minimize", 1, true)
        or name:find("Maximize", 1, true) or name:find("Next", 1, true)
        or name:find("Prev", 1, true)
    if iconName then
        SkinIconButtonBase(frame, owner, metrics)
    elseif metrics.menuPopup then
        Attach(owner, frame, menuRowSpecs[metrics.allowImplicitProtected], metrics)
    elseif objectType == "Button" and Call(frame, "GetFontString") then
        -- Unknown text buttons keep their native art; add only the theme
        -- hover outline so menus remain consistently readable.
        Attach(owner, frame, textButtonSpecs[metrics.allowImplicitProtected], metrics)
    end
end

local function TrackNode(frame, owner, metrics, buttonTracked, skipText)
    if not skipText then NS.BlizzardYellow.TrackFrame(frame) end
    if metrics.menuPopup then NS.BlizzardYellow.TrackMenuSelection(frame) end
    NS.Checkmarks.TrackFrame(frame, owner, buttonTracked, metrics.append and metrics)
    local _, dropdown = NS.Checkmarks.TrackDropdown(frame, owner)
    return dropdown
end

local function SkinRootChrome(frame, owner, metrics)
    if metrics.preserveRootArt then return end
    local targets = metrics.rootChromeTargets
    FadeFields(owner, frame, separatorFields, targets)
    FadeChrome(frame, owner, targets)
    local atlases = anonymousChromeAtlases
    if metrics.surfaceTargets[frame] then
        if metrics.matchWindow and not NS.Client.isForever then
            -- SetupArtwork applies the neutral or faction NineSlice directly to the root.
            FadeDialogBorderChrome(owner, frame, targets)
            atlases = matchBackground
        else
            Shared.ConcealPortraitChrome(frame, owner, targets)
        end
    end
    FadeAtlasRegions(frame, owner, targets, atlases)
    if metrics.menuPopup then
        FadeAtlasRegions(frame, owner, targets, menuBackgroundAtlases)
    end
end

-- buttonTracked: the node is a child of a node this pass visited, whose
-- Checkmarks child pass (TrackNode) already tracked its button textures.
local function SkinNode(frame, owner, metrics, isRoot, buttonTracked)
    local objectType = Kit.ObjectType(frame)
    if objectType == "Button" then
        -- LegacyWindows supplies all four visual states for these two buttons.
        if frame == MerchantPrevPageButton or frame == MerchantNextPageButton then return end
        -- Native container identity survives the Suite's reagent-slot reparenting.
        local container = Field(frame, "containerFrame")
        if Safety.Public(container) and NS.SuiteOwnership.IsBagShell(container)
            and NS.SuiteOwnership.Owns("bagWindows") then return end
    end
    local name = ObjectName(frame)
    -- EnsureRoot and successful button surfaces already repair native gold.
    -- Popup selection and accent-only routes retain their original ordering.
    local deferText = objectType == "Button" and not isRoot and not metrics.menuPopup and not metrics.accentOnly
    local dropdown = TrackNode(frame, owner, metrics, buttonTracked, deferText or isRoot and metrics.rootTextTracked)
    if LooksLikeScrollBox(frame, name) then
        metrics.dynamicScrollBoxes[frame] = true
    end

    -- HUD systems frequently own secure descendants or semantic artwork whose
    -- geometry and textures must stay native. Accent-only catalog entries
    -- deliberately stop after recoloring already-existing text and verified
    -- Blizzard glyph textures. They create no regions, fade no artwork, and
    -- never alter scripts, anchors, attributes, visibility, or actions.
    if metrics.accentOnly then return end

    if isRoot then
        -- Reuse the public name already read above. Pooled rows need no PvP lookups.
        if name == "PVPMatchResults" or name == "PVPMatchScoreboard" then
            local window = Field(_G, name)
            if Safety.Public(window) and frame == window then metrics.matchWindow = name end
        end
        SkinRootChrome(frame, owner, metrics)
        return
    end

    FadeFields(owner, frame, separatorFields)
    if objectType == "Button" then
        -- ChatConfig.lua owns ChatWindowTab and CombatConfigTab chrome and
        -- selection states; keep ControlSkin off their pooled/static tabs.
        if (Field(frame, "ActiveMiddle") ~= nil
            and Kit.ParentIs(frame, Field(Field(_G, "ChatConfigFrame"), "ChatTabManager")))
            or (name:find("CombatConfigTab", 1, true) == 1
                and Kit.ParentIs(frame, Field(_G, "ChatConfigBackgroundFrame"))) then
            if deferText then NS.BlizzardYellow.TrackFrame(frame) end
            return
        end
    end
    if objectType == "Button" or IsDropdown(frame, nil, dropdown) then
        local applied = SkinButton(frame, owner, metrics, name, dropdown)
        if deferText then
            local states = NS.ControlSkin.states
            local state = applied and states and states[frame]
            if not state or not state.enabled or state.owner ~= owner or state.windowAction then
                NS.BlizzardYellow.TrackFrame(frame)
            end
        end
        if not applied then
            SkinUnknownButton(frame, owner, metrics, name, objectType)
        end
        if objectType == "Button" then
            SkinItemIconButton(frame, owner, metrics, name)
        end
    elseif objectType == "EditBox" then
        SkinInput(frame, owner, metrics, name)
    elseif objectType == "CheckButton" then
        SkinIconButtonBase(frame, owner, metrics)
    elseif LooksLikeScrollBar(frame, objectType, name) then
        SkinScrollBar(frame, owner, metrics)
    elseif objectType == "Frame" or objectType == "ScrollFrame" or objectType == "ScrollBox" then
        SkinPanel(frame, owner, metrics, name)
    end
end


Shared.childPanelSpecs = childPanelSpecs
Shared.menuRowSpecs = menuRowSpecs
Shared.ChildPanelRole = ChildPanelRole
Shared.AttachChildSurface = AttachChildSurface
Shared.SkinButton = SkinButton
Shared.SkinIconButtonBase = SkinIconButtonBase
Shared.SkinInput = SkinInput
Shared.SkinScrollBar = SkinScrollBar
Shared.SkinNode = SkinNode
local panelButtonSlices = { "Left", "Middle", "Right" }
local sharedButtonSlices = { "Left", "Center", "Right" }
local friendsListButtons = { "FriendsFrameAddFriendButton", "FriendsFrameSendMessageButton" }
local whoFrameButtons = { "WhoFrameWhoButton", "WhoFrameAddFriendButton", "WhoFrameGroupInviteButton" }
local footerButtonSpec = {
    role = "button", activeRole = "buttonPrimary",
    useControlShape = true, pillHeight = 22, inset = 1, allowImplicitProtected = true,
}

local function ConcealPanelButtonSlices(button, owner, shared)
    local slices = shared and sharedButtonSlices or panelButtonSlices
    for index = 1, #slices do
        local slice = Field(button, slices[index])
        if Safety.Public(slice) and Kit.ParentIs(slice, button) then
            NS.Cosmetics.HideDecoration(slice, owner)
        end
    end
end

local function FinishPanelButton(parent, button, owner, metrics, shared)
    if not Safety.Public(button) or not Kit.ParentIs(button, parent) or not CanSkin(button, true) then return end
    local currentOwner = NS.ControlSkin.GetOwner(button)
    if not currentOwner and shared then
        if not SkinButton(button, owner, metrics) then return end
    elseif not currentOwner then
        if not NS.ControlSkin.ApplyButton(button, owner, footerButtonSpec) then return end
        CountControl(owner, button, metrics)
    elseif currentOwner ~= owner and currentOwner ~= "uipanel-buttons" then
        return
    end
    ConcealPanelButtonSlices(button, owner, shared)
end

local function FinishFriendsFrame(frame, owner, metrics)
    local friendsList = Field(_G, "FriendsListFrame")
    if Safety.Public(friendsList) and Kit.ParentIs(friendsList, frame) then
        for index = 1, #friendsListButtons do
            FinishPanelButton(friendsList, Field(_G, friendsListButtons[index]), owner, metrics)
        end
    end
    local ignoreList = Field(frame, "IgnoreListWindow")
    if Safety.Public(ignoreList) and Kit.ParentIs(ignoreList, frame) then
        FinishPanelButton(ignoreList, Field(ignoreList, "UnignorePlayerButton"), owner, metrics)
    end
    local whoFrame = Field(_G, "WhoFrame")
    if not Safety.Public(whoFrame) or not Kit.ParentIs(whoFrame, frame) then return end
    for index = 1, #whoFrameButtons do
        FinishPanelButton(whoFrame, Field(_G, whoFrameButtons[index]), owner, metrics)
    end
    local whoInset = Field(_G, "WhoFrameListInset")
    if Safety.Public(whoInset) and Kit.ParentIs(whoInset, whoFrame) and CanSkin(whoInset, true) then
        AttachChildSurface(owner, whoInset, childPanelSpecs.panel, metrics)
        FadeChrome(whoInset, owner)
        Shared.ConcealPanelArt(whoInset, owner, metrics.rootChromeTargets)
    end
    local whoEdit = Field(_G, "WhoFrameEditBox")
    if Safety.Public(whoEdit) and Kit.ParentIs(whoEdit, whoFrame) and CanSkin(whoEdit, true) then
        SkinInput(whoEdit, owner, metrics, "WhoFrameEditBox")
    end
    local whoBar = Field(whoFrame, "ScrollBar")
    if Safety.Public(whoBar) and Kit.ParentIs(whoBar, whoFrame) then
        SkinScrollBar(whoBar, owner, metrics)
    end
end

local function FinishGossipFooter(frame, owner, metrics)
    local page = Field(frame, "GreetingPanel")
    if not Safety.Public(page) or not Kit.ParentIs(page, frame) then return end
    local button = Field(page, "GoodbyeButton")
    if not Safety.Public(button) or not Kit.ParentIs(button, page) or not metrics.controlTargets[button] then return end
    ConcealPanelButtonSlices(button, owner)
end

-- Blizzard_PVPMatch uses lower-case keys on Results and upper-case keys on
-- Scoreboard. Both expose the three filter tabs even when children are opaque.
local matchInsetTop = { "InsetBorderTopLeft", "InsetBorderTop", "InsetBorderTopRight" }
local matchStripEdges = { "InsetBorderTop", "InsetBorderBottom" }
local function MatchChild(parent, key, metrics)
    local child = Field(parent, key)
    if Safety.Public(child) and Kit.ParentIs(child, parent) and CanSkin(child, metrics.allowImplicitProtected) then
        return child
    end
end

local function FinishMatchWindow(frame, owner, metrics, results)
    local forever = NS.Client.isForever
    if results then
        local overlay = not forever and metrics.surfaceTargets[frame] and MatchChild(frame, "overlay", metrics)
        if overlay and not metrics.preserveRootArt then
            local crest = Field(overlay, "decorator")
            if Safety.Public(crest) and Kit.ParentIs(crest, overlay) then Fade(owner, crest, metrics.rootChromeTargets) end
        end
        local footer = MatchChild(frame, "buttonContainer", metrics)
        if footer then
            if not forever then FinishPanelButton(footer, Field(footer, "requeueButton"), owner, metrics) end
            FinishPanelButton(footer, Field(footer, "leaveButton"), owner, metrics, forever)
        end
    elseif forever then
        local close = Field(frame, "ClosePanelButton")
        if Safety.Public(close) and close and not metrics.controlTargets[close] and Kit.ParentIs(close, frame) then
            SkinIconButtonBase(close, owner, metrics, "CloseButton")
        end
    end
    local content = MatchChild(frame, results and "content" or "Content", metrics)
    if not content then return end
    local bar = Field(content, results and "scrollBar" or "ScrollBar")
    if Safety.Public(bar) and bar and not metrics.scrollTargets[bar] and Kit.ParentIs(bar, content) then
        SkinScrollBar(bar, owner, metrics)
    end
    local strip = MatchChild(content, results and "tabContainer" or "TabContainer", metrics)
    if metrics.surfaceTargets[content] or AttachChildSurface(owner, content, childPanelSpecs.panel, metrics) then
        if forever then
            -- Camelot uses a NineSlice child and anonymous stone textures.
            FadeAtlasRegions(content, owner, nil, matchContentAtlases)
            local headers = MatchChild(content, results and "scrollCategories" or "ScrollCategories", metrics)
            if headers then FadeAtlasRegions(headers, owner, nil, matchContentAtlases) end
        else
            if results then FadeChrome(content, owner) end
            FadeFields(owner, content, matchInsetTop)
            if strip then FadeFields(owner, strip, matchStripEdges) end
        end
    end
    local tabs = Field(frame, "Tabs")
    if not strip or not Safety.Public(tabs) or type(tabs) ~= "table" then return end
    -- Only a tab missed by the tree walk needs the native parent chain.
    local group
    for i = 1, 3 do
        local tab = tabs[i]
        if Safety.Public(tab) and tab and not metrics.controlTargets[tab] then
            group = group or MatchChild(strip, results and "tabGroup" or "TabGroup", metrics)
            if not group then return end
            if Kit.ParentIs(tab, group) then SkinButton(tab, owner, metrics) end
        end
    end
end

function Shared.FinishWindowControls(frame, owner, metrics)
    if metrics.accentOnly then return end
    if frame == Field(_G, "GossipFrame") then
        FinishGossipFooter(frame, owner, metrics)
    elseif frame == Field(_G, "FriendsFrame") then
        FinishFriendsFrame(frame, owner, metrics)
    elseif metrics.matchWindow then
        FinishMatchWindow(frame, owner, metrics, metrics.matchWindow == "PVPMatchResults")
    end
end

-- TrackNode adopts direct child buttons, too. A dedicated native list paints
-- its own actions and rows while the generic adapter owns only its shell.
function Shared.SkinNativeListRoot(frame, owner, metrics)
    metrics.nodes = 1
    SkinRootChrome(frame, owner, metrics)
end
