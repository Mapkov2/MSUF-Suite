local _, NS = ...

-- Clean-room Retail skin for Blizzard_ProfessionsBook (loaded between
-- MajorWindows.lua and MajorWindowsItems.lua in TOC order; MajorWindowsItems
-- clears NS.MajorWindowsShared as the last reader). Verified against
-- Gethe/wow-ui-source live/ptr Blizzard_ProfessionsBook.{xml,lua},
-- Blizzard_ProfessionsBookTemplates.xml, Mainline/Blizzard_ProfessionsBookTemplates.xml
-- and Blizzard_HelpPlate.{xml,lua}.
--
-- Owns only verified decorative chrome, addon-owned surfaces/borders/glyphs
-- and reversible readability colors/shadows/crops. Blizzard anchors, clicks,
-- tooltips, secure profession buttons and data state remain native.
local Shared = NS.MajorWindowsShared
local MajorWindows = NS.MajorWindows

local Safety = NS.Safety
local Field = Safety.Field
local Read = Safety.Read
local Call = Safety.Call
local Public = Safety.Public
local HasMethod = Safety.HasMethod
local Kit = NS.AdapterKit
local Attach = Kit.Reconcile
local Ensure = Kit.Ensure
local Conceal = Kit.ConcealDecoration
local ApplyGeneric = Shared.ApplyGeneric
local CategoryEnabled = Shared.CategoryEnabled
local PANEL_EDGE = Shared.PANEL_EDGE
local PROFESSION_BOOK_MODE = Shared.PROFESSION_BOOK_MODE

local COMBAT_KEY = "major-windows:professions-book"
local BAR_TEXTURE = NS.path .. "Media\\Bars\\MSUF_Smooth.tga"
local PRIMARY_CARDS = { "PrimaryProfession1", "PrimaryProfession2" }
local SECONDARY_CARDS = { "SecondaryProfession1", "SecondaryProfession2", "SecondaryProfession3" }
local SPELL_BUTTON_KEYS = { "SpellButton1", "SpellButton2" }
local STATUS_BAR_ART = { "BGLeft", "BGRight", "BGMiddle", "capLeft", "capRight" }
local ICON_CROP_LOW, ICON_CROP_HIGH = 0.08, 0.92

-- Keep glass shells continuous across the five tiled profession cards while
-- framing each section crisply in both Glass and Solid looks.
local CARD_SPEC = {
    role = "card", radius = 6, inset = -4, forceEdge = true,
    keepGlassFill = false, interactive = false, allowImplicitProtected = true,
}
-- Inset -1 places the 1px border outside the StatusBar fill so the fill
-- never overdraws the dark-track rim.
local STATUS_BAR_SPEC = {
    role = "input", radius = 3, inset = -1, forceEdge = true,
    interactive = false, allowImplicitProtected = true,
}
-- MainHelpPlateButton is 64x64 with 20px HitRectInsets (24x24 clickable area
-- centered inside the 24px title bar). Inset 22 draws a crisp 20x20 button.
local HELP_BUTTON_SPEC = {
    role = "button", radius = 5, inset = 22, forceEdge = true, pillHeight = 20,
    regions = { "I", "Ring" }, allowImplicitProtected = true,
}

local hookedBooks = Kit.WeakSet()
local hookedButtons = Kit.WeakSet()
local helpGlyphs = Kit.WeakSet()
local sectionDividers = Kit.WeakSet()
local spellBorders = Kit.WeakSet()

local function Global(name)
    return Field(_G, name)
end

local function CanCreateOnCard(frame)
    return Safety.CanCreateRegions(frame, not NS.IsCombatLocked())
end

local function EnsureBookState(state)
    local prof = state.profBook
    if prof then return prof end
    local subOwner = "major-windows:professions:" .. tostring(state.owner)
    prof = {
        subOwner = subOwner,
        cosmetics = { owner = subOwner, surfaces = state.surfaces },
        shadows = Kit.WeakSet(),
        icons = Kit.WeakSet(),
        barTextures = Kit.WeakSet(),
        rankAnchors = Kit.WeakSet(),
        spellBorders = Kit.WeakSet(),
    }
    state.profBook = prof
    return prof
end

local function ApplyReadableShadow(prof, fontString)
    if not fontString or not Kit.CanPaint(fontString)
        or not HasMethod(fontString, "SetShadowOffset") then return end
    if not prof.shadows[fontString] then
        local ox, oy = Kit.ReadValues(fontString.GetShadowOffset, fontString)
        local sr, sg, sb, sa = Safety.ReadColor(fontString, "GetShadowColor")
        if type(ox) == "number" and type(oy) == "number" then
            prof.shadows[fontString] = { ox, oy, sr, sg, sb, sa }
        end
    end
    fontString:SetShadowOffset(1, -1)
    if HasMethod(fontString, "SetShadowColor") then
        fontString:SetShadowColor(0, 0, 0, 0.85)
    end
end

local function ThemeText(state, prof, fontString, role)
    if not fontString then return end
    Kit.SetTextColor(state.textColors, fontString, role, true)
    ApplyReadableShadow(prof, fontString)
end

local function CaptureTexCoords(texture)
    local ulx, uly, llx, lly, urx, ury, lrx, lry = Call(texture, "GetTexCoord")
    if Public(ulx) and Public(lry) and type(ulx) == "number" and type(lry) == "number" then
        return { ulx, uly, llx, lly, urx, ury, lrx, lry }
    end
    return { 0, 1, 0, 1 }
end

local function RestoreTexCoords(texture, coords)
    if not coords or not HasMethod(texture, "SetTexCoord") then return end
    if #coords == 8 then
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4],
            coords[5], coords[6], coords[7], coords[8])
    else
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    end
end

local function CaptureIconState(prof, icon, cropOnly)
    local saved = prof.icons[icon]
    if saved then return saved end
    saved = {
        cropOnly = cropOnly == true,
        texCoords = CaptureTexCoords(icon),
    }
    if not cropOnly then
        saved.blendMode = Read(icon, "GetBlendMode") or "BLEND"
        saved.desaturated = Read(icon, "IsDesaturated") == true
        saved.alpha = Read(icon, "GetAlpha") or 1
    end
    prof.icons[icon] = saved
    return saved
end

local function ConcealPortrait(prof, root)
    local cosmetics = prof.cosmetics
    Conceal(cosmetics, Field(root, "Portrait"))
    Conceal(cosmetics, Field(root, "portrait"))
    local container = Field(root, "PortraitContainer")
    if not container then return end
    Conceal(cosmetics, Field(container, "Portrait"))
    Conceal(cosmetics, Field(container, "portrait"))
    Kit.ConcealRegions(cosmetics, container)
end

local function PaintHelpGlyph(glyph)
    if not glyph or not Kit.CanPaint(glyph) then return end
    glyph:SetTextColor(NS.Theme.GetColor("text"))
end

local function SkinHelpButton(prof, root)
    local helpButton = Field(root, "MainHelpButton") or Global("ProfessionsBookFrameTutorialButton")
    if not helpButton or not CanCreateOnCard(helpButton) then return end
    local cosmetics = prof.cosmetics
    Conceal(cosmetics, Field(helpButton, "Ring"))
    Conceal(cosmetics, Field(helpButton, "I"))
    Kit.SuppressVertexAlpha(cosmetics, Field(helpButton, "BigIPulse"))
    Kit.SuppressVertexAlpha(cosmetics, Field(helpButton, "RingPulse"))
    Kit.SkinControl(cosmetics, helpButton, HELP_BUTTON_SPEC)
    local glyph = helpGlyphs[helpButton]
    if not glyph and HasMethod(helpButton, "CreateFontString") then
        glyph = helpButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        glyph:SetPoint("CENTER", helpButton, "CENTER", 0, 0)
        glyph:SetText("i")
        helpGlyphs[helpButton] = glyph
    end
    if glyph then
        PaintHelpGlyph(glyph)
        glyph:Show()
    end
    prof.helpButton = helpButton
end

local function PaintSectionDivider(divider)
    if not divider or not Kit.CanPaint(divider) then return end
    local r, g, b, a = NS.Theme.GetColor("borderSoft")
    divider:SetColorTexture(r, g, b, (a or 1) * 0.65)
end

local function SkinSectionDivider(prof, content, primary2)
    if not content or not primary2 or not CanCreateOnCard(content) then return end
    local divider = sectionDividers[content]
    if not divider and HasMethod(content, "CreateTexture") then
        divider = content:CreateTexture(nil, "ARTWORK")
        divider:SetHeight(1)
        divider:SetPoint("TOPLEFT", primary2, "BOTTOMLEFT", -4, -18)
        divider:SetPoint("TOPRIGHT", primary2, "BOTTOMRIGHT", 4, -18)
        sectionDividers[content] = divider
    end
    if divider then
        PaintSectionDivider(divider)
        divider:Show()
        prof.divider = divider
    end
end

local function StylePrimaryIcon(prof, card, unlearned)
    local icon = Field(card, "icon")
    if icon and Kit.CanPaint(icon) then
        CaptureIconState(prof, icon, false)
        if HasMethod(icon, "SetBlendMode") then icon:SetBlendMode("BLEND") end
        if HasMethod(icon, "SetDesaturated") then icon:SetDesaturated(unlearned) end
        if HasMethod(icon, "SetAlpha") then icon:SetAlpha(unlearned and 0.45 or 1) end
        if HasMethod(icon, "SetTexCoord") then
            icon:SetTexCoord(ICON_CROP_LOW, ICON_CROP_HIGH, ICON_CROP_LOW, ICON_CROP_HIGH)
        end
    end
    local iconBorder = Field(card, "IconBorder") or Field(card, "iconBorder")
    if iconBorder then
        if icon and CanCreateOnCard(card) then
            Kit.SkinItemIcon(card, prof.subOwner, icon, iconBorder, true, false)
        end
        Conceal(prof.cosmetics, iconBorder)
    end
end

local function CenterRankText(prof, statusBar, rankText)
    if not rankText or prof.rankAnchors[rankText] or not Kit.CanPaint(rankText)
        or Read(rankText, "GetNumPoints") ~= 1 then return end
    local point, relTo, relPoint, ox, oy = Kit.ReadValues(rankText.GetPoint, rankText, 1)
    if point ~= "CENTER" or relTo ~= statusBar or relPoint ~= "CENTER"
        or type(ox) ~= "number" or type(oy) ~= "number" then return end
    if oy == 0 then return end
    prof.rankAnchors[rankText] = { statusBar = statusBar, x = ox, y = oy }
    if HasMethod(rankText, "ClearAllPoints") then rankText:ClearAllPoints() end
    rankText:SetPoint("CENTER", statusBar, "CENTER", ox, 0)
end

local function SkinStatusBar(state, prof, card)
    local statusBar = Field(card, "StatusBar") or Field(card, "statusBar")
    if not statusBar then return nil end
    local cosmetics = prof.cosmetics
    for index = 1, #STATUS_BAR_ART do
        Conceal(cosmetics, Field(statusBar, STATUS_BAR_ART[index]))
    end
    if CanCreateOnCard(statusBar) then
        Ensure(state, statusBar, STATUS_BAR_SPEC)
    end
    local barTexture = Field(statusBar, "Bar") or Call(statusBar, "GetStatusBarTexture")
    if barTexture and Kit.CanPaint(barTexture) then
        if prof.barTextures[barTexture] == nil then
            local original = Read(barTexture, "GetTextureFilePath") or Read(barTexture, "GetTexture")
            if original ~= nil then prof.barTextures[barTexture] = original end
        end
        if HasMethod(barTexture, "SetTexture") then
            barTexture:SetTexture(BAR_TEXTURE)
        end
        NS.Checkmarks.TrackTexture(barTexture, prof.subOwner, "accentBright")
    end
    local rankText = Field(statusBar, "rankText")
    if rankText then
        CenterRankText(prof, statusBar, rankText)
        ApplyReadableShadow(prof, rankText)
        if Kit.IsShown(Field(statusBar, "capped")) then
            Kit.ForgetTextColor(state.textColors, rankText)
        else
            Kit.SetTextColor(state.textColors, rankText, "title", true)
        end
    end
    return statusBar
end

local function PaintSpellBorder(record, icon, shown)
    local theme = NS.DB and NS.DB.theme or NS.Defaults.theme
    local style = theme.iconBorderStyle or NS.Defaults.theme.iconBorderStyle
    local visible = shown == true and style ~= "off" and icon ~= nil
    local thickness = theme.iconBorderThickness
    local padding = theme.iconBorderPadding
    if icon and (record.anchoredIcon ~= icon or record.anchoredThickness ~= thickness
        or record.anchoredPadding ~= padding) then
        NS.IconSkin.AnchorLines(record.lines, icon, thickness, padding)
        record.anchoredIcon = icon
        record.anchoredThickness = thickness
        record.anchoredPadding = padding
    end
    local r, g, b, a = NS.Theme.GetColor("iconBorder")
    a = (a or 1) * (tonumber(theme.iconBorderOpacity) or 1)
    local painted = record.painted
    if painted[1] ~= r or painted[2] ~= g or painted[3] ~= b or painted[4] ~= a then
        for index = 1, 4 do record.lines[index]:SetColorTexture(r, g, b, a) end
        painted[1], painted[2], painted[3], painted[4] = r, g, b, a
    end
    if record.shown ~= visible and not NS.IsCombatLocked() then
        record.shown = visible
        if visible then record.holder:Show() else record.holder:Hide() end
    end
end

local function EnsureSpellBorder(prof, card, button, icon)
    local record = spellBorders[button]
    if not record then
        if NS.IsCombatLocked() or not icon or not CanCreateOnCard(card) then return nil end
        local holder = Safety.CreateChildFrame("Frame", card)
        holder:EnableMouse(false)
        local level = Read(button, "GetFrameLevel") or Read(card, "GetFrameLevel") or 1
        holder:SetFrameLevel(level + 2)
        local lines = {
            holder:CreateTexture(nil, "OVERLAY", nil, 1),
            holder:CreateTexture(nil, "OVERLAY", nil, 1),
            holder:CreateTexture(nil, "OVERLAY", nil, 1),
            holder:CreateTexture(nil, "OVERLAY", nil, 1),
        }
        record = { holder = holder, lines = lines, painted = {} }
        spellBorders[button] = record
    end
    prof.spellBorders[button] = record
    PaintSpellBorder(record, icon, Kit.IsShown(button))
    return record
end

local function ResolveSpellTextRole(colors, spellString)
    local r, g, b, a = Safety.ReadColor(spellString, "GetTextColor")
    if colors.roles[spellString] and Kit.ShowsTextColor(colors, spellString, r, g, b, a) then
        return colors.roles[spellString]
    end
    -- Blizzard sets PASSIVE_SPELL_FONT_COLOR (dark brown) for passive skills
    -- and NORMAL_FONT_COLOR (bright gold) for active skills. Classify from
    -- luminance without reading global color constants.
    if r and r < 0.7 and g < 0.6 then return "muted" end
    return "text"
end

local function FadeSpellNameFrame(prof, button)
    local name = Read(button, "GetName")
    if type(name) ~= "string" or name == "" then return end
    local nameFrame = Global(name .. "NameFrame")
    if Kit.ParentIs(nameFrame, button) then Conceal(prof.cosmetics, nameFrame) end
end

local OnSpellButtonUpdated

local function SkinSpellButton(state, prof, card, button)
    if not button then return end
    FadeSpellNameFrame(prof, button)
    local icon = Field(button, "IconTexture")
    if icon and Kit.CanPaint(icon) then
        CaptureIconState(prof, icon, true)
        if HasMethod(icon, "SetTexCoord") then
            icon:SetTexCoord(ICON_CROP_LOW, ICON_CROP_HIGH, ICON_CROP_LOW, ICON_CROP_HIGH)
        end
    end
    EnsureSpellBorder(prof, card, button, icon)
    local spellString = Field(button, "spellString")
    if spellString then
        local role = ResolveSpellTextRole(state.textColors, spellString)
        ThemeText(state, prof, spellString, role)
    end
    ThemeText(state, prof, Field(button, "subSpellString"), "muted")
    if not hookedButtons[button] then
        hookedButtons[button] = Kit.HookFunction(button, "UpdateButton", OnSpellButtonUpdated)
    end
end

local function SkinProfessionCard(state, prof, card, isPrimary)
    if not card then return nil end
    if CanCreateOnCard(card) then
        Ensure(state, card, CARD_SPEC)
    end
    local statusBar = SkinStatusBar(state, prof, card)
    local missingHeader = Field(card, "missingHeader")
    local unlearned = Kit.IsShown(missingHeader) and not Kit.IsShown(statusBar)
    if isPrimary or Field(card, "icon") ~= nil then
        StylePrimaryIcon(prof, card, unlearned)
    end
    ThemeText(state, prof, Field(card, "ProfessionName") or Field(card, "professionName"), "title")
    ThemeText(state, prof, Field(card, "specialization"), "accentAlt")
    ThemeText(state, prof, Field(card, "Rank") or Field(card, "rank"), "muted")
    ThemeText(state, prof, missingHeader, "title")
    ThemeText(state, prof, Field(card, "missingText"), "muted")
    for index = 1, #SPELL_BUTTON_KEYS do
        SkinSpellButton(state, prof, card, Field(card, SPELL_BUTTON_KEYS[index]))
    end
    return statusBar
end

local function ResolveContent(root)
    return Field(root, "ProfessionsContentFrame") or Global("ProfessionsContentFrame")
end

local function ForEachActiveOwner(callback, arg1, arg2)
    if MajorWindows.activeOwnerCount == 0 or not CategoryEnabled("profession") then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active and state.profBook then
            callback(state, state.profBook, arg1, arg2)
        end
    end
end

local function RefreshProfessionBook()
    if MajorWindows.activeOwnerCount == 0 or not CategoryEnabled("profession") then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(COMBAT_KEY, RefreshProfessionBook)
        return
    end
    local root = Global("ProfessionsBookFrame")
    if not root then return end
    local content = ResolveContent(root)
    ForEachActiveOwner(function(state, prof)
        ConcealPortrait(prof, root)
        SkinHelpButton(prof, root)
        local primary2 = Field(content, "PrimaryProfession2") or Global("PrimaryProfession2")
        SkinSectionDivider(prof, content, primary2)
        ThemeText(state, prof, Kit.Path(root, "TitleContainer", "TitleText"), "title")
        for index = 1, #PRIMARY_CARDS do
            local key = PRIMARY_CARDS[index]
            SkinProfessionCard(state, prof, Field(content, key) or Global(key), true)
        end
        for index = 1, #SECONDARY_CARDS do
            local key = SECONDARY_CARDS[index]
            SkinProfessionCard(state, prof, Field(content, key) or Global(key), false)
        end
    end)
end

local function SyncCardFromHook(state, prof, card)
    local isPrimary = Field(card, "icon") ~= nil
    SkinProfessionCard(state, prof, card, isPrimary)
end

local function HandleProfessionFormatted(_, card)
    if not card or not Public(card) then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(COMBAT_KEY, RefreshProfessionBook)
    end
    ForEachActiveOwner(SyncCardFromHook, card)
end

local function HandleStatusBarUpdated(_, card)
    if not card or not Public(card) then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(COMBAT_KEY, RefreshProfessionBook)
    end
    ForEachActiveOwner(SkinStatusBar, card)
end

local function HandleSpellButtonUpdated(button)
    if not button or not Public(button) then return end
    local card = Read(button, "GetParent")
    if not card then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(COMBAT_KEY, RefreshProfessionBook)
    end
    ForEachActiveOwner(SkinSpellButton, card, button)
end

local OnProfessionFormatted = Safety.Isolated(HandleProfessionFormatted)
local OnStatusBarUpdated = Safety.Isolated(HandleStatusBarUpdated)
OnSpellButtonUpdated = Safety.Isolated(HandleSpellButtonUpdated)

local function InstallBookHooks(root)
    if hookedBooks[root] then return end
    local a = Kit.HookFunction(root, "FormatProfession", OnProfessionFormatted)
    local b = Kit.HookFunction(root, "UpdateStatusBar", OnStatusBarUpdated)
    hookedBooks[root] = a or b
end

local function SkinProfessionBook(root, state)
    local applied, reason = ApplyGeneric(root, state.owner, PROFESSION_BOOK_MODE)
    if not applied then return false, reason end

    local prof = EnsureBookState(state)
    local cosmetics = prof.cosmetics
    Conceal(cosmetics, Global("ProfessionsBookPage1"))
    Conceal(cosmetics, Global("ProfessionsBookPage2"))
    ConcealPortrait(prof, root)
    ThemeText(state, prof, Kit.Path(root, "TitleContainer", "TitleText"), "title")
    SkinHelpButton(prof, root)

    local content = ResolveContent(root)
    Attach(state, content, PANEL_EDGE)
    local bookFades = NS.ContentMotion.Watch(root, state.owner)
    local primary2
    for index = 1, #PRIMARY_CARDS do
        local key = PRIMARY_CARDS[index]
        local card = Field(content, key) or Global(key)
        if index == 2 then primary2 = card end
        local statusBar = SkinProfessionCard(state, prof, card, true)
        if not bookFades then NS.ContentMotion.Watch(statusBar, state.owner) end
    end
    SkinSectionDivider(prof, content, primary2)
    for index = 1, #SECONDARY_CARDS do
        local key = SECONDARY_CARDS[index]
        local card = Field(content, key) or Global(key)
        local statusBar = SkinProfessionCard(state, prof, card, false)
        if not bookFades then NS.ContentMotion.Watch(statusBar, state.owner) end
    end
    InstallBookHooks(root)
    return true, "applied"
end

local function RestoreIcons(prof)
    for icon, saved in pairs(prof.icons) do
        if Kit.CanPaint(icon) then
            RestoreTexCoords(icon, saved.texCoords)
            if not saved.cropOnly then
                if HasMethod(icon, "SetBlendMode") then icon:SetBlendMode(saved.blendMode) end
                if HasMethod(icon, "SetDesaturated") then icon:SetDesaturated(saved.desaturated) end
                if HasMethod(icon, "SetAlpha") then icon:SetAlpha(saved.alpha) end
            end
        end
        prof.icons[icon] = nil
    end
end

local function RestoreShadows(prof)
    for fontString, saved in pairs(prof.shadows) do
        if Kit.CanPaint(fontString) then
            if HasMethod(fontString, "SetShadowOffset") then
                fontString:SetShadowOffset(saved[1], saved[2])
            end
            if saved[3] and HasMethod(fontString, "SetShadowColor") then
                fontString:SetShadowColor(saved[3], saved[4], saved[5], saved[6])
            end
        end
        prof.shadows[fontString] = nil
    end
end

local function DisableProfessionBook(state)
    local prof = state and state.profBook
    if not prof then return end
    if prof.helpButton then
        local glyph = helpGlyphs[prof.helpButton]
        if glyph then glyph:Hide() end
    end
    if prof.divider then prof.divider:Hide() end
    for button, record in pairs(prof.spellBorders) do
        record.shown = false
        record.holder:Hide()
        prof.spellBorders[button] = nil
    end
    for rankText, saved in pairs(prof.rankAnchors) do
        if Kit.CanPaint(rankText) and HasMethod(rankText, "SetPoint") then
            if HasMethod(rankText, "ClearAllPoints") then rankText:ClearAllPoints() end
            rankText:SetPoint("CENTER", saved.statusBar, "CENTER", saved.x, saved.y)
        end
        prof.rankAnchors[rankText] = nil
    end
    RestoreShadows(prof)
    RestoreIcons(prof)
    NS.Checkmarks.UntrackOwner(prof.subOwner)
    for barTexture, original in pairs(prof.barTextures) do
        if Kit.CanPaint(barTexture) and HasMethod(barTexture, "SetTexture") then
            barTexture:SetTexture(original)
        end
        prof.barTextures[barTexture] = nil
    end
    NS.IconSkin.DisableOwner(prof.subOwner)
    NS.ControlSkin.DisableOwner(prof.subOwner)
    NS.Cosmetics.RestoreOwner(prof.subOwner)
    state.profBook = nil
end

Shared.groupSkinners["profession-book"] = SkinProfessionBook
MajorWindows.RefreshProfessionBook = RefreshProfessionBook
MajorWindows.DisableProfessionBook = DisableProfessionBook
