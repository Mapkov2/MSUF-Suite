local _, P = ...
local M, Tr, NATIVE_TEXT_FONT = P.M, P.Tr, _G.STANDARD_TEXT_FONT
local Style = P.Suite.NameplateStyle
local NativeBit = Style.NativeBit
local ID, PAGE, WHITE = "nameplates", "suite_nameplates", "Interface\\Buttons\\WHITE8X8"
local AURA_SAMPLES = {
    debuffs = { "Interface\\Icons\\Spell_Shadow_CurseOfTounges",
        "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
        "Interface\\Icons\\Spell_Shadow_ShadowWordPain" },
    buffs = { "Interface\\Icons\\Spell_Holy_WordFortitude",
        "Interface\\Icons\\Spell_Holy_Renew" },
    control = { "Interface\\Icons\\Spell_Frost_FrostNova" },
}
local Markers = P.NameplatesEditorMarkers
local State = P.NameplatesPreviewState
local function Extras() return P.NameplatesPreviewExtras end
-- A setting of the plate type a sample draws as (m: the sample's metrics); Global: one of the settings no plate type owns.
local Get = State.Value
local function Global(key) return State.Setting(nil, key) end

local function NativeCastDetail(m, key, index, fallback)
    if Get(m, "look") ~= 2 and Global("enemyCastDisplay") == 2 then return Global(key) end
    return NativeBit("nameplateCastBarDisplay", index, fallback)
end
local function NativeToggle(m, key, cvar)
    local mode = Get(m, "look") ~= 2 and Global(key) or 1
    if mode ~= 1 then return mode == 2 end
    return Style.NativeToggle(cvar, false)
end
local function AuraScale(m)
    if Get(m, "look") ~= 2 and Global("auraScaleMode") == 2 then return Global("auraScalePercent") / 100 end
    local value = C_CVar.GetCVar("nameplateAuraScale")
    return P.Suite.Public(value) and tonumber(value) or 1
end

-- The sample uses Blizzard's current public setup values. Its element offsets
-- then start from the same native anchors that Layout.lua displaces at runtime.
local function SetupNumber(key, fallback)
    local value = NamePlateSetupOptions[key]
    if P.Suite.Public(value) and type(value) == "number" and value == value then return value end
    return fallback
end

local function SetupOption(key, fallback)
    local value = NamePlateSetupOptions[key]
    if P.Suite.Public(value) and type(value) == type(fallback) then return value end
    return fallback
end

local function DebuffPadding(m)
    local configured = Global("auraDebuffPadding")
    if Get(m, "look") ~= 2 and configured and configured >= 0 then return configured end
    local value = GetCVarNumberOrDefault(NamePlateConstants.DEBUFF_PADDING_CVAR)
    if P.Suite.Public(value) and type(value) == "number" and value == value then return value end
    return 0
end

local function Fill(owner, layer)
    local texture = owner:CreateTexture(nil, layer or "ARTWORK")
    texture:SetTexture(WHITE)
    return texture
end
local function Tint(texture, hex, alpha)
    local r, g, b = P.RGB(hex)
    texture:SetVertexColor(1, 1, 1, 1)
    texture:SetColorTexture(r, g, b, alpha or 1)
end

local function Text(owner, value, size, color)
    local label = owner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont(NATIVE_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12, "OUTLINE")
    label:SetText(Tr(value))
    if color then label:SetTextColor(unpack(color)) end
    return label
end

local function SampleRegion(parent, width, height)
    local frame = CreateFrame("Button", nil, parent)
    frame:SetSize(width, height)
    return frame
end

local function AuraGroup(parent, textures, reverse, empty)
    local size, step = 22, 24
    local group = SampleRegion(parent, #textures * step - 2, size)
    group.icons = {}
    if empty then return group end
    for index, path in ipairs(textures) do
        local slot = reverse and #textures - index or index - 1
        local edge = Fill(group, "BACKGROUND")
        edge:SetSize(size, size)
        edge:SetPoint("LEFT", group, "LEFT", slot * step, 0)
        edge:SetColorTexture(0, 0, 0, 0.95)
        local icon = group:CreateTexture(nil, "ARTWORK")
        group.icons[index] = { edge = edge, icon = icon }
        icon:SetTexture(path)
        icon:SetSize(size - 2, size - 2)
        icon:SetPoint("CENTER", edge, "CENTER")
        if index == 1 then
            local stack = Text(group, "2", 9, { 1, 1, 1 })
            stack:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
            group.icons[index].stack = stack
        end
    end
    return group
end

local function PreviewFont(region, view, prefix, nativeSize, nativeOnly, field)
    if not nativeOnly then
        local text = P.Suite.NameplateText
        local size, color = text.PaintFont(region, view, prefix, nativeSize, NATIVE_TEXT_FONT, P.StylePreviewFont, field == "HealthText")
        if field then
            if field ~= "HealthText" then color = text.Tint(view, prefix .. field, color) end
            if color then region:SetTextColor(color.r, color.g, color.b, color.a)
            else region:SetTextColor(1, 1, 1, 1) end
        end
        return size
    end
    P.StylePreviewFont(region, NATIVE_TEXT_FONT, nativeSize, "OUTLINE")
    if field then region:SetTextColor(1, 1, 1, 1) end
    region:SetShadowColor(0, 0, 0, 0)
    region:SetShadowOffset(0, 0)
    return nativeSize
end

local BASELINE_SHIFTED = { Name = true, HealthText = true, CastText = true, CastTime = true, CastTarget = true }
local function Place(s, frame, point, owner, relative, x, y, key)
    local m = s.metrics
    frame:ClearAllPoints()
    if key and m.styled then
        x = x + (Get(m, s.prefix .. key .. "OffsetX") or 0)
        y = y + (Get(m, s.prefix .. key .. "OffsetY") or 0)
        if BASELINE_SHIFTED[key] then y = y + (m.textBaseline or 0) end
    end
    frame:SetPoint(point, owner, relative, x, y)
end

-- One sample plate (s) per side. Its regions are created once, in this order.
local function BuildBar(editor, s, cell)
    local prefix = s.prefix
    local bar = CreateFrame("Button", nil, cell)
    bar:SetSize(206, 20)
    bar:SetPoint("CENTER", cell, "CENTER", 0, -4)
    if M.RegisterControlMetadata and not s.static then
        M.RegisterControlMetadata(bar,
            P.Meta(PAGE, ID, "preview." .. prefix, "action", "suite_nameplates_preview"),
            prefix == "enemy" and "Enemy nameplate preview" or "Friendly nameplate preview", "button")
    end
    s.bar = bar
    -- The game widens the health bar from the left and grows it upward: the
    -- resize grips keep the right and bottom edges (critic B1).
    bar._npGrow = { 1, 0 }
    s.back = Fill(bar, "BACKGROUND")
    s.back:SetAllPoints(bar)
    s.back:SetDrawLayer("BACKGROUND", 1)
    s.nativeBorder = bar:CreateTexture(nil, "BACKGROUND")
    s.progress = Fill(bar, "ARTWORK")
    s.progress:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    s.progress:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    s.progress:SetWidth(100)
    s.pattern = bar:CreateTexture(nil, "ARTWORK", nil, 5)
    s.pattern:SetAllPoints(s.progress)
    s.selectedBar = bar:CreateTexture(nil, "OVERLAY")
    s.aggro = Fill(bar, "OVERLAY")
    s.aggro:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 0)
    s.aggro:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 0)
    s.aggro:SetHeight(2)
    Tint(s.aggro, "ffe93a")
    s.aggroFlash = Fill(bar, "OVERLAY")
    s.aggroFlash:SetAllPoints(bar)
    Tint(s.aggroFlash, "ffff00", 0.24)
    s.border = Style.CreateBorder(bar)
    s.healthText = SampleRegion(cell, 78, 18)
    s.value = Text(s.healthText, "", 10, { 1, 1, 1 })
    s.value:SetAllPoints(s.healthText)
    s.value:SetWidth(78)
    s.value:SetJustifyH("RIGHT")
end

local function BuildNameAndLevel(s, cell)
    local prefix = s.prefix
    s.name = CreateFrame("Button", nil, cell)
    s.name:SetSize(118, 20)
    s.name:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    s.nameText = Text(s.name, prefix == "enemy" and "Mire Laborer" or "Friendly Player", 12, { 1, 1, 1 })
    s.nameText:SetPoint("LEFT", s.name, "LEFT", 0, 0)
    s.nameText:SetWidth(118)
    s.nameText:SetJustifyH("LEFT")
    s.nameText:SetMaxLines(1)
    s.nameText:SetWordWrap(false)
    s.level = SampleRegion(cell, 24, 16)
    s.levelBack = Fill(s.level, "BACKGROUND")
    s.levelBack:SetAllPoints(s.level)
    Tint(s.levelBack, "191714")
    s.levelSelected = s.level:CreateTexture(nil, "OVERLAY")
    s.levelSelected:SetAtlas("ui-hud-nameplates-levelindicator-rectangle-selected")
    s.levelSelected:SetPoint("TOPLEFT", s.level, "TOPLEFT", -3, 3)
    s.levelSelected:SetPoint("BOTTOMRIGHT", s.level, "BOTTOMRIGHT", 3, -4)
    s.levelSkull = s.level:CreateTexture(nil, "OVERLAY")
    s.levelSkull:SetPoint("CENTER", s.level, "CENTER")
    s.levelText = s.level:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlateLevel")
    s.levelText:SetAllPoints(s.level)
    s.levelText:SetJustifyH("RIGHT")
end

local function Marker(editor, s, cell, kind, color, keyX, keyY)
    local handle = CreateFrame("Button", nil, cell)
    handle:SetSize(22, 22)
    local back = Fill(handle, "BACKGROUND")
    back:SetAllPoints(handle)
    Tint(back, color, 0.18)
    local icon = Fill(handle, "OVERLAY")
    icon:SetPoint("CENTER", handle, "CENTER", 0, 0)
    editor:Bind(handle, s.prefix .. "." .. kind,
        Tr("%s marker"):format(Tr(kind)), keyX, keyY, s.prefix, { scopeLabel = true })
    return handle, back, icon
end

local function BuildMarkers(editor, s, cell)
    local prefix = s.prefix
    local eliteMarker, eliteBack, eliteIcon = Marker(editor, s, cell, "elite", "9370db",
        prefix .. "EliteOffsetX", prefix .. "EliteOffsetY")
    local questMarker, questBack, questIcon = Marker(editor, s, cell, "quest", "ff7e00",
        prefix .. "QuestOffsetX", prefix .. "QuestOffsetY")
    s.markers = {
        { handle = eliteMarker, back = eliteBack, icon = eliteIcon, kind = "elite",
          enabledKey = prefix .. "EliteMarker", size = prefix .. "EliteMarkerSize", color = "enemyMinibossColor",
          x = prefix .. "EliteOffsetX", y = prefix .. "EliteOffsetY", roles = { [3] = true, [4] = true } },
        { handle = questMarker, back = questBack, icon = questIcon, kind = "quest",
          enabledKey = prefix .. "QuestMarker", size = prefix .. "QuestMarkerSize", color = "enemyQuestColor",
          x = prefix .. "QuestOffsetX", y = prefix .. "QuestOffsetY", roles = { [5] = true } },
    }
end

local function BuildCast(s, cell)
    local prefix = s.prefix
    s.cast = SampleRegion(cell, 206, 10)
    local castBack = Fill(s.cast, "BACKGROUND")
    s.castBack = castBack
    castBack:SetAllPoints(s.cast)
    castBack:SetAtlas("ui-castingbar-background")
    -- Keep the StatusBar separate from the drag handle.
    local castProgress = CreateFrame("StatusBar", nil, s.cast)
    castProgress:SetAllPoints(s.cast)
    castProgress:EnableMouse(false)
    castProgress:SetMinMaxValues(0, 100)
    castProgress:SetValue(65)
    castProgress:SetStatusBarTexture("ui-castingbar-filling-standard")
    castProgress:SetStatusBarColor(1, 1, 1, 1)
    s.cast._npProgress = castProgress
    s.castProgress = castProgress
    s.castName = SampleRegion(castProgress, 206, 14)
    s.castText = Text(s.castName, prefix == "enemy" and "Rite of Agony" or "Friendly Cast", 10, { 1, 1, 1 })
    s.castText:SetAllPoints(s.castName)
    s.castText:SetJustifyH("LEFT")
    s.castTime = SampleRegion(castProgress, 38, 14)
    s.castTimeText = Text(s.castTime, "2.3s", 10, { 1, 1, 1 })
    s.castTimeText:SetAllPoints(s.castTime)
    s.castTimeText:SetJustifyH("LEFT")
    s.castIcon = SampleRegion(cell, 14, 14)
    s.castIcon:SetPoint("RIGHT", s.cast, "LEFT", -2, 0)
    local castIconFill = Fill(s.castIcon, "ARTWORK")
    castIconFill:SetAllPoints(s.castIcon)
    castIconFill:SetTexture(136197)
    s.castIconFill = castIconFill
end

local function BuildAurasAndPower(editor, s, cell)
    s.auras = AuraGroup(cell, AURA_SAMPLES.debuffs, false, s.static and not editor.hasDebuffs)
    s.buffs = AuraGroup(cell, AURA_SAMPLES.buffs, true, s.static)
    s.control = AuraGroup(cell, AURA_SAMPLES.control, false, s.static)
    s.softTarget = SampleRegion(cell, 24, 24)
    Extras().BuildSoftTarget(s)
end

local function BuildRaidAndDetails(s, cell)
    s.raid = SampleRegion(cell, 22, 22)
    s.raidTexture = Fill(s.raid, "ARTWORK")
    s.raidTexture:SetAllPoints(s.raid)
    s.raidTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
    s.raid._npTexture = s.raidTexture
    s.classificationBase = SampleRegion(cell, 20, 20)
    s.classificationBase:EnableMouse(false)
    s.classification = SampleRegion(cell, 20, 20)
    s.nativeElite = Fill(s.classification, "OVERLAY")
    s.nativeElite:SetAllPoints(s.classification)
    s.nativeElite:SetAtlas("nameplates-icon-elite-gold")
    if not s.cast then return end
    s.shield = SampleRegion(s.castProgress, 14, 14)
    local shieldIcon = Fill(s.shield, "OVERLAY")
    shieldIcon:SetAllPoints(s.shield)
    shieldIcon:SetAtlas("nameplates-InterruptShield")
    s.castTarget = SampleRegion(s.castProgress, 64, 14)
    s.castTargetText = Text(s.castTarget, "Mapko", 10, { 1, 1, 1 })
    s.castTargetText:SetAllPoints(s.castTarget)
end

local function BindElements(editor, s)
    local prefix = s.prefix
    local regions = { Health = s.bar, Name = s.name, Level = s.level, HealthText = s.healthText, Cast = s.cast,
        CastText = s.castName, CastTime = s.castTime,
        Auras = s.auras, Buffs = s.buffs, ControlAura = s.control, SoftTarget = s.softTarget,
        RaidIcon = s.raid, Classification = s.classification, CastIcon = s.castIcon, CastShield = s.shield,
        CastTarget = s.castTarget }
    if s.static then
        for _, handle in pairs(regions) do editor:Bind(handle) end
        Markers.BindTarget(editor, s)
        return
    end
    for _, element in ipairs(Style.Elements) do
        editor:Bind(regions[element.key], prefix .. "." .. element.key, Tr(element.label),
            prefix .. element.key .. "OffsetX", prefix .. element.key .. "OffsetY",
            prefix == "enemy" and element.section or (element.section == "auras" or element.section == "signals")
                and element.section or "friendly", { scopeLabel = true })
    end
    Markers.BindTarget(editor, s)
end

-- Forever loads the Camelot constants and level frame, reserving space on the right.
local function Metrics(editor, s, m)
    local prefix, X = s.prefix, P.Suite.NameplateExtensions
    local scope = State.SampleScope(editor, prefix)
    m.scope, m.view = scope, State.View(scope)
    m.skinDisabled = Get(m, "enabled") == false or not X.SkinEnabled(State.Config(), scope)
    local selectedStyle = Get(m, "nativeStyle")
    m.style = Style.NativeStyleValue(selectedStyle)
    m.classic = Style.ClassicNativePlate(selectedStyle)
    m.forever = P.Suite.Client.isForever
    m.friendlyNPC, m.player = scope == "friendlyNpc", scope == "friendly" or scope == "enemy" and editor.enemyPlayer == true
    m.npcWorldName = m.friendlyNPC and Get(m, "friendlyNPCs") == 4
    local friendlyDisplay = Get(m, "friendlyNamesOnly")
    m.groupOnly = not m.skinDisabled and prefix == "friendly" and not m.friendlyNPC
        and not editor.editFullPlate and (friendlyDisplay == 3 or friendlyDisplay == 5)
    m.nameOnlyScope = not (m.skinDisabled or editor.editFullPlate) and X.CustomNameOnly(State.Config(), scope, true) and scope or nil
    m.namesOnly = m.npcWorldName or m.nameOnlyScope ~= nil or prefix == "friendly" and not m.friendlyNPC and not editor.editFullPlate
        and (friendlyDisplay == 2 or friendlyDisplay == 3 or friendlyDisplay == 1
            and Style.NativeToggle("nameplateShowOnlyNameForFriendlyPlayerUnits", false))
    local nativeScale = Style.PlateScaleData(Style.NativeSizeChoice(m.view), m.classic) or Style.PlateScaleData(3, m.classic)
    local nativeH, nativeV = SetupNumber("horizontalScale", nativeScale[1]), SetupNumber("verticalScale", nativeScale[2])
    m.styled = not (m.skinDisabled or m.npcWorldName) and Get(m, "look") ~= 2 and Get(m, prefix)
    local ownScale = m.styled and Style.PlateScaleData(Get(m, "plateSize"), m.classic) or nil
    m.horizontal, m.vertical, m.customPlateSize = ownScale and ownScale[1] or nativeH, ownScale and ownScale[2] or nativeV, ownScale ~= nil
    local barH, barV = m.namesOnly and nativeH or m.horizontal, m.namesOnly and nativeV or m.vertical
    m.plateAuraRatio, m.classificationScale = ownScale and ownScale[4] / nativeScale[4] or 1, SetupNumber("classificationScale", barH)
    local ratioV = nativeV > 0 and barV / nativeV or 1
    local inset = (m.customPlateSize and not m.namesOnly) and 12 * barH or SetupNumber("insetWidth", 12 * barH)
    m.nativeLevel = m.forever and not m.namesOnly
    m.levelMode = P.NameplatesPreviewDecor.LevelMode(editor, prefix, m.classic, m.namesOnly)
    m.nativeLevelWidth = m.nativeLevel and SetupNumber("playerLevelDiffWidth", 28 * m.classificationScale) or 0
    local contentWidth = (m.classic and 152 or m.forever and 190 or 230) * barH - 2 * inset
    local geometry = m.styled and Get(m, "barGeometry") or 1
    local totalWidth, uniformHealth, uniformCast, uniformIcon = Style.BarDimensions(geometry, selectedStyle, barH, barV)
    if totalWidth then contentWidth = totalWidth - 2 * inset end
    -- Forever anchors the badge outside the bar. Only the control rows follow it.
    local badge = m.nativeLevel and (geometry ~= 2 or m.levelMode == "badge")
    m.controlGap = badge and m.nativeLevelWidth + 5 or (m.classic and 20.75 * barH or 0)
    m.classicInset = m.classic and 24.25 * (m.namesOnly and barH or nativeH) or 0
    m.widthDelta = m.styled and Get(m, prefix .. "HealthWidthDelta") or 0
    m.heightDelta = m.styled and Get(m, prefix .. "HealthHeightDelta") or 0
    m.barWidth = contentWidth - m.classicInset + m.widthDelta
    m.castBaseWidth = contentWidth - m.classicInset
    m.castWidth = Style.CastWidth(m.castBaseWidth, m.barWidth, m.styled and Get(m, prefix .. "CastWidthMode"),
        Get(m, prefix .. "CastManualWidth") or 160, m.styled and Get(m, prefix .. "CastWidthDelta") or 0)
    m.castWidthDelta = m.castWidth - m.castBaseWidth
    m.healthX = -(m.classic and 8.625 * barH or 0) - m.widthDelta / 2
    m.castX = m.classic and 8.625 * barH or 0
    local style = m.style
    local healthHeight = m.classic and 10 or (style == 0 or style == 2 or style == 3) and 20 or m.forever and 13 or 10
    m.nativeBarHeight = uniformHealth or SetupNumber("healthBarHeight", healthHeight * nativeV) * ratioV
    local nativeCastHeight = (style == 2 or style == 4) and 16 or m.classic and 10 or m.forever and 6 or 10
    local castBaseHeight = uniformCast or SetupNumber("castBarHeight", nativeCastHeight * nativeV) * ratioV
    local iconHeight = uniformIcon or SetupNumber("castIconHeight", (m.classic and 14 or 12) * nativeV) * ratioV
    local iconWidth = uniformIcon or SetupNumber("castIconWidth", iconHeight / ratioV) * ratioV
    m.castHeight, m.iconWidth, m.iconHeight = Style.CastDimensions(
        m.styled and Get(m, prefix .. "CastHeight"), m.styled and Get(m, prefix .. "CastIconSize"),
        castBaseHeight, iconWidth, iconHeight)
    m.classicCast = SetupOption("useClassicCastBar", m.classic)
    m.castInside = SetupOption("spellNameInsideCastBar", style == 2 or style == 4)
    local fallbackAnchor = m.classic and 3 or (style == 0 or style == 2) and 1 or 2
    m.nameAnchor = SetupNumber("unitNameAnchorStyle", fallbackAnchor)
    P.NameplatesPreviewLayout.NativeHeader(m, SetupOption)
    m.nameSpacing = SetupNumber("healthBarToNameAboveSpacing", (m.classic and 4 or 2) * barV)
    m.castSpacing = SetupNumber("castBarToHealthBarSpacing", (m.classic and 4 or 2) * barV)
    return m
end

-- Bar and cast frame geometry, and the sample's enemy type for this render.
local function RenderFrames(editor, s, m)
    local prefix, bar, cell = s.prefix, s.bar, s.cell
    local barHeight = m.nativeBarHeight + m.heightDelta
    bar:SetSize(m.barWidth, barHeight)
    bar._npNativeWidth, bar._npNativeHeight = m.barWidth - m.widthDelta, m.nativeBarHeight
    Place(s, bar, "CENTER", cell, "CENTER", m.healthX, -4 + m.heightDelta / 2, "Health")
    if s.cast then
        s.cast:SetSize(m.castWidth, m.castHeight)
        s.cast._npNativeWidth = m.castBaseWidth
        s.castName:SetWidth(m.castWidth)
    end
    P.NameplatesPreviewDecor.ApplySampleOpacity(editor, s, m)
    local savedRole = prefix == "enemy" and Get(m, "enemyPreviewRole") or nil
    if prefix == "enemy" and editor.scope ~= "neutral" and editor.previewRole and editor.previewRoleSource ~= savedRole then
        editor.previewRole, editor.sampleScenario = nil, nil
    end
    m.role = prefix == "enemy" and not editor.enemyPlayer and (editor.questSample and 5 or editor.previewRole or savedRole) or nil
    m.descriptor = m.role and Style.Roles[m.role]
end

-- The sample's name (no caption above the plate: the preview is the plate).
local function RenderSampleName(editor, s, m)
    local prefix, descriptor = s.prefix, m.descriptor
    if descriptor then
        s.nameText:SetText(Tr(descriptor.sample))
    elseif prefix == "enemy" then
        P.SetTranslatedText(s.nameText, P.Suite.NameplateText.Sample("friendly"))
    end
    local visible = m.skinDisabled or Get(m, "look") == 2 or Get(m, prefix .. "NameVisible") ~= false or m.npcWorldName
        or editor.textSample == "Name"
    s.name:SetShown(visible and editor:LayerOn("name")
        and (editor.textSample == "Name" or not (m.groupOnly and editor.friendlyOutsider)))
    if prefix == "friendly" then
        P.SetTranslatedText(s.nameText, m.friendlyNPC and Tr("Friendly Elite") or P.Suite.NameplateText.Sample("friendly"))
    end
end

local function RenderVisibility(editor, s, m)
    local prefix, namesOnly, friendlyNPC = s.prefix, m.namesOnly, m.friendlyNPC
    if m.skinDisabled then s.cell:Hide() end
    s.bar:SetShown(not namesOnly and editor:LayerOn("health"))
    local castMode = Get(m, "look") == 2 and 1 or Get(m, "enemyCastEnabled")
    local nativeCast = C_CVar.GetCVar("nameplateShowCastBars")
    s.cell.previewCastAllowed = not namesOnly and castMode ~= 3 and (castMode ~= 1 or not P.Suite.Public(nativeCast) or nativeCast ~= "0")
    if not s.static and prefix == editor.sampleKind and s.cell.previewCastAllowed then editor.forceCastDemo = nil end
    m.castDemo = prefix == editor.sampleKind and editor.forceCastDemo == true and not (s.static or editor.compact or namesOnly or m.skinDisabled)
    m.showCast = editor:LayerOn("cast") and ((editor.castSample and not m.npcWorldName and not m.nameOnlyScope)
        or (s.cell.previewCastAllowed or m.castDemo) and s.state.cast and editor.castingSample ~= false)
    s.cell.previewCastShown, s.cell.previewCastBlocked = m.showCast and not m.skinDisabled, m.skinDisabled or namesOnly or not s.state.cast
    if s.cast then s.cast:SetShown(m.showCast) end
    local group = P.NameplatesEditorLayers.AuraGroup(editor, prefix)
    local model, view = P.Suite.NameplateAuraDisplay, m.view
    local auraScale = AuraScale(m)
    local scope = model.Scope(prefix)
    local styled = m.styled
    for index, frame in ipairs({ s.buffs, s.auras, s.control }) do
        local key = model.Prefix(scope, model.NativeRows[index])
        -- A player's one control icon scales with its frame (LossOfControlFrame), every other row only by its icons.
        local whole = frame == s.control and m.player
        frame.iconScale = whole and 1 or auraScale
        frame:SetScale((whole and auraScale or 1) * (m.plateAuraRatio or 1) * (styled and view[key .. "Scale"] or 100) / 100)
        frame:SetAlpha((styled and view[key .. "Alpha"] or 100) / 100)
        frame:SetFrameLevel(s.cell:GetFrameLevel() + (styled and view[key .. "Layer"] or 0) + 1)
    end
    s.auras:SetShown(not namesOnly and editor:LayerOn("auras")
        and (editor.auraSample == "Auras" or model.NativeShown(view, group, "Debuffs")))
    s.buffs:SetShown(not namesOnly and editor:LayerOn("buffs")
        and (editor.auraSample == "Buffs" or model.NativeShown(view, group, "Buffs")))
    s.control:SetShown(not namesOnly and editor:LayerOn("controlAura")
        and (editor.auraSample == "ControlAura" or model.NativeShown(view, group, "Control")))
end

local function RoleColorShown(editor, m)
    local role, inDungeon = m.role, editor.inDungeon
    local scopeColor = inDungeon and Get(m, "enemyColorsInDungeons") or not inDungeon and Get(m, "enemyColorsOutside")
    local kindColor = role and (role ~= 5 or Get(m, "enemyQuestColors"))
    return kindColor and scopeColor and editor:LayerOn("roleFill") and Get(m, "look") ~= 2
        and Get(m, "enemyRoleColors")
        and (role < 12 or Get(m, "enemyTankMode")) -- Tank safe has no switch of its own.
        and (role == 12 or Get(m, "enemy" .. m.descriptor.key .. "Enabled"))
end

local function RenderHealth(editor, s, m)
    local prefix = s.prefix
    s.healthText:SetWidth(78)
    local visible = m.skinDisabled or Get(m, "look") == 2 or Get(m, prefix .. "HealthTextVisible") ~= false
    Tint(s.back, Get(m, prefix .. "BackdropColor"), (Get(m, prefix .. "BackdropAlpha") or 100) / 100)
    s.back:SetShown(not m.skinDisabled and not s.healthBackgroundPath and Get(m, "look") ~= 2 and editor:LayerOn("backdrop")
        and Get(m, prefix .. "BackdropEnabled") and Get(m, prefix .. "BackdropAlpha") > 0)
    m.roleFillColor = not m.skinDisabled and RoleColorShown(editor, m) and P.Suite.HostBridge.NameplateRoleHex(m.view, m.descriptor.key, m.scope)
    local hex = m.roleFillColor or State.NativeHealth(m)
    m.healthColor = hex
    if prefix == "enemy" and not m.skinDisabled and Get(m, "look") ~= 2 then
        hex = P.NameplatesAuraDraft.Color(m.scope) or hex
    end
    hex = Extras().AggroHealth(editor, s, m, hex)
    local bars = m.barSettings
    local focusTexture = s.state.focus and bars.nativeFocusHealthFillTexture
    local fillKey = focusTexture and focusTexture ~= "" and focusTexture or bars.nativeHealthFillTexture
    P.NameplatesPreviewDecor.PaintHealthFill(s, hex, not m.skinDisabled and fillKey or nil, Tint)
    s.progress:SetWidth(m.barWidth * s.state.health / 100)
    Extras().HealthChange(s, not m.skinDisabled and Get(m, "healthChange") == 2)
    P.NameplatesPreviewDecor.PaintHealthGradient(s, m)
    local customThreat = Get(m, "look") ~= 2 and Get(m, "threatSignalMode") == 2
    local flashOn = customThreat and Get(m, "threatFlash")
        or not customThreat and NativeBit("nameplateThreatDisplay", 2, false)
    local highlightOn = customThreat and Get(m, "threatHighlight")
        or not customThreat and NativeBit("nameplateThreatDisplay", 1, false)
    Tint(s.aggro, Get(m, "threatHighlightColorEnabled") and Get(m, "threatHighlightColor") or "ffe93a")
    Tint(s.aggroFlash, Get(m, "threatFlashColorEnabled") and Get(m, "threatFlashColor") or "ffff00", 0.24)
    -- Aggro is a state of the plate: the Aggro sample, or a selected aggro part.
    local showAggro = editor:LayerOn("status") and (State.Get(editor, "aggro") or editor.allStatusSamples)
    s.aggro:SetShown(prefix == "enemy" and showAggro and editor:LayerOn("threatHighlight") and highlightOn)
    s.aggroFlash:SetShown(prefix == "enemy" and showAggro and editor:LayerOn("threatFlash") and flashOn)
    -- CVars.InfoDisplay writes enemyTextMode into shared nameplateInfoDisplay
    -- whenever hostile styling is active, so friendly health bars follow it too.
    local mode = Global("enemy")
        and (State.Setting("enemy", "look") ~= 2 or State.Setting("neutral", "look") ~= 2)
        and Global("enemyTextMode") or 1
    local health = s.state.health
    local showPercent = mode == 1 and NativeBit("nameplateInfoDisplay", 1, true) or mode == 2 or mode == 4
    local showValue = mode == 1 and NativeBit("nameplateInfoDisplay", 2, false) or mode == 3 or mode == 4
    s.value:SetText(showValue and (P.NameplatesPreviewLayout.HealthValue(health) .. (showPercent and " " .. health .. "%" or ""))
        or (showPercent and health .. "%" or ""))
    if editor.textSample == "HealthText" and not (showPercent or showValue) then s.value:SetText(health .. "%") end
    s.healthText:SetShown(not m.namesOnly and editor:LayerOn("healthText")
        and (editor.textSample == "HealthText" or visible and (showPercent or showValue)))
    local c = m.barSettings
    local styled = m.styled and not m.namesOnly
    local border = styled and editor:LayerOn("border") and Style.OutlineSize(c[prefix .. "OutlineMode"],
        c[prefix .. "BorderEnabled"], c[prefix .. "BorderSize"], c.hideHealthBarBorders)
    Extras().Border(s, border or 0, c[prefix .. "BorderColor"])
end

local function RenderTarget(editor, s, m)
    local level = s.level
    local rightGap = level:IsShown() and (m.levelMode == "badge" and m.forever and m.nativeLevelWidth + 5
        or m.levelMode == "classic" and SetupNumber("levelIconWidth", 15 * m.horizontal) + 4) or 0
    local leftGap = level:IsShown() and (m.levelMode == "number" and m.forever and level:GetWidth() + 4
        or m.levelMode == "badge" and not m.forever and level:GetWidth() + 4) or 0
    local status, all = editor.statusSample, editor.showAll
    -- "~= false": the composite draws the arrows until the Sample menu takes the target away.
    local targeted = not m.namesOnly and editor:LayerOn("target") and (all or not status or status == "target")
        and (State.Shown(editor, "target") or status == "target" or editor.allStatusSamples)
    Markers.PaintTarget(s, not m.skinDisabled and targeted, rightGap, leftGap, editor.statusOffsetSample, m.barSettings)
end

local function RenderFonts(s, m)
    local prefix = s.prefix
    local baseFont = (m.classic and 10 or m.forever and 14 or 12) * m.vertical
    local nativeNameSize = m.customPlateSize and baseFont or SetupNumber("healthBarFontHeight", baseFont)
    local nativeCastSize = m.customPlateSize and 10 * m.vertical or SetupNumber("castBarFontHeight", 10 * m.vertical)
    local view = m.view
    PreviewFont(s.nameText, view, prefix, nativeNameSize, m.npcWorldName or m.skinDisabled)
    if s.cast then
        local castSize = PreviewFont(s.castText, view, prefix .. "Cast", nativeCastSize, m.skinDisabled, "Text")
        PreviewFont(s.castTimeText, view, prefix .. "Cast", nativeCastSize, m.skinDisabled, "Time")
        PreviewFont(s.castTargetText, view, prefix .. "Cast", nativeCastSize, m.skinDisabled, "Target")
        if not m.classicCast then s.castName:SetHeight(math.max(14, castSize)) end
        s.castTime:SetHeight(math.max(14, P.NameplatesPreviewDecor.CastTimeSize(s, castSize)))
        s.castTarget:SetHeight(math.max(14, castSize))
    end
    local healthSize = PreviewFont(s.value, view, prefix, nativeNameSize, m.skinDisabled, "HealthText")
    local height = math.ceil(math.max(healthSize, s.value:GetStringHeight() or 0))
    s.healthText:SetHeight(math.max(18, height + 4))
end

local function CastText(s, m)
    local cast, text = s.cast, s.castName
    if m.classicCast then
        Place(s, text, "TOPLEFT", cast, "TOPLEFT", 0, -m.vertical, "CastText")
        text:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", m.styled and Get(m, s.prefix .. "CastTextOffsetX") or 0,
            -m.vertical + (m.textBaseline or 0) + (m.styled and Get(m, s.prefix .. "CastTextOffsetY") or 0))
    else
        Place(s, text, "LEFT", cast, m.castInside and "LEFT" or "BOTTOMLEFT",
            m.iconWidth + 2, m.castInside and 0 or -m.iconHeight / 2, "CastText")
    end
end

local function RenderCast(editor, s, m)
    local prefix, cast = s.prefix, s.cast
    local spellShown = editor:LayerOn("castText")
        and (editor.castSample == "CastText" or NativeCastDetail(m, "enemyCastSpellName", 1, true))
    s.castName:SetShown(m.showCast and spellShown)
    -- Blizzard anchors the castbar to the plate, not the movable health container.
    Place(s, cast, "TOP", s.cell, "CENTER", m.castX, -4 - m.nativeBarHeight / 2 - m.castSpacing, "Cast")
    CastText(s, m)
    Place(s, s.castTime, "LEFT", cast, "RIGHT", 4, 0, "CastTime")
    local elapsed = Get(m, prefix .. "CastTimeFormat") == 2
    s.castTime:SetWidth(elapsed and 90 or 38)
    s.castTime:SetShown(m.showCast and not m.skinDisabled and editor:LayerOn("castTime")
        and (m.castDemo or editor.castSample == "CastTime" or Get(m, "look") ~= 2 and Get(m, prefix .. "CastTimeEnabled")))
    -- The cast keeps playing while castbar parts are edited; an interrupted cast stands still.
    P.NameplatesPreviewLayout.PaintCastTime(s, m.showCast == true and (not s.static or s.overviewAnimating == true)
        and not (editor.compact or editor.castingSample == false or State.Get(editor, "interrupted")), elapsed)
end

local function RenderCastAndAuras(editor, s, m)
    if s.cast then RenderCast(editor, s, m) end
    local prefix = s.prefix
    -- DebuffListFrame starts at HealthBarsContainer.LEFT, with its bottom above the bar or name.
    -- Suite compensates for the name offset independently at runtime.
    Place(s, s.auras, "BOTTOMLEFT", s.bar, "TOPLEFT", m.classic and -3.5 * m.horizontal or 0,
        DebuffPadding(m) + (m.nameAnchor == 1 and 0 or m.nameSpacing + s.name:GetHeight()), "Auras")
    Place(s, s.buffs, "RIGHT", s.classificationBase, "LEFT", -5, 0, "Buffs")
    local badge = m.nativeLevel and m.levelMode == "badge" and s.level:IsShown()
    Place(s, s.control, "LEFT", badge and s.level or s.bar, "RIGHT", badge and 5 or 5 + m.controlGap, 0, "ControlAura")
    -- Blizzard anchors this to the nameplate root, independently of a
    -- dragged health container.
    Place(s, s.softTarget, "BOTTOM", s.cell, "CENTER", 0, 34, "SoftTarget")
    local softKind = prefix == "enemy" and (editor.softInteract and "Interact" or "Enemy") or "Friend"
    local status = editor.statusSample
    local softTargetOn = NativeToggle(m, "softTargetIconGate", "SoftTargetNameplateSize")
        and NativeToggle(m, "softTarget" .. softKind, "SoftTargetIcon" .. softKind)
    local softSample = status == "SoftTarget" or State.Shown(editor, "soft") or not status and editor.allStatusSamples
    s.softTarget:SetShown(not m.npcWorldName and editor:LayerOn("softTarget") and softSample
        and (softTargetOn or editor.statusOffsetSample == "SoftTarget"))
    Extras().SoftTarget(editor, s)
end

local function RenderRaid(editor, s, m)
    local prefix, raid = s.prefix, s.raid
    local styled = m.styled
    P.NameplatesPreviewDecor.PlaceRaid(s, m, styled, Place)
    local status = editor.statusSample
    -- "~= false": the skull until the Sample menu picks another mark or none.
    local marked = State.Shown(editor, "raid")
    s.raidTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. (editor.raidIndex or 8))
    raid:SetShown(not (m.npcWorldName or m.nameOnlyScope) and editor:LayerOn("raidIcon") and marked
        and (not styled or Get(m, prefix .. "RaidIcon") or editor.statusOffsetSample == "RaidIcon"))
    local size = styled and Get(m, prefix .. "RaidIconSize") or 22
    raid:SetSize(marked and size or 0, size)
    s.classificationBase:ClearAllPoints()
    s.classificationBase:SetPoint("RIGHT", raid, "LEFT", 0, 0)
    Place(s, s.classification, "CENTER", s.classificationBase, "CENTER",
        styled and -Get(m, prefix .. "RaidIconOffsetX") or 0, styled and -Get(m, prefix .. "RaidIconOffsetY") or 0, "Classification")
    local role = m.role
    if role == 3 then s.nativeElite:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star")
    else s.nativeElite:SetAtlas("nameplates-icon-elite-gold") end
    local rarityMode = Get(m, "look") == 2 and 1 or Get(m, "enemyRarityIcon")
    local showRarity = rarityMode == 2 or rarityMode == 1 and NativeBit("nameplateInfoDisplay", 3, true)
    local classificationSample = status == "Classification" or editor.showAll
        or not status and (editor.allStatusSamples or role == 3 or role == 4)
    -- Never on a friendly plate (NamePlateFriendlyFrameOptions.showClassificationIndicator).
    local showClassification = classificationSample and prefix == "enemy" and not m.nameOnlyScope and (editor.showAll or not marked)
        and editor:LayerOn("classification") and (showRarity or editor.statusOffsetSample == "Classification")
    s.classification:SetShown(showClassification)
    s.classificationBase:SetWidth(showClassification and 20 or 0) -- Blizzard ClassificationFrame collapsesLayout.
end
local function RenderCastDetails(editor, s, m)
    local cast = s.cast
    if m.classicCast then
        s.shield:SetSize(0, 0)
        Place(s, s.shield, "TOPLEFT", cast, "TOPLEFT", -20 * m.horizontal, 11 * m.vertical, "CastShield")
        s.shield:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", 13 * m.horizontal + (m.styled and Get(m, s.prefix .. "CastShieldOffsetX") or 0),
            -13 * m.vertical + (m.styled and Get(m, s.prefix .. "CastShieldOffsetY") or 0))
    else
        local relative = m.castInside and "LEFT" or "BOTTOMLEFT"
        s.shield:SetSize(SetupNumber("castBarShieldWidth", m.iconWidth), SetupNumber("castBarShieldHeight", m.iconHeight))
        Place(s, s.shield, "RIGHT", cast, relative, m.iconWidth, m.castInside and 0 or -m.iconHeight / 2, "CastShield")
    end
    -- The shield is the uninterruptible cast's: a state (the Uninterruptible sample, or the shield selected).
    local locked = State.Get(editor, "uninterruptible")
    s.shield:SetShown(m.showCast and editor:LayerOn("castShield") and locked)
    local showIcon = m.showCast and editor:LayerOn("castIcon") and (editor.castSample == "CastIcon"
        or (not locked or m.classicCast) and NativeCastDetail(m, "enemyCastSpellIcon", 2, false))
    if showIcon then P.NameplatesPreviewDecor.CastIcon(s, Place, SetupNumber) end
    s.castIcon:SetShown(showIcon)
    Place(s, s.castTarget, "TOPRIGHT", cast, "BOTTOMRIGHT", 0, -1, "CastTarget")
    local targetShown = editor:LayerOn("castTarget")
        and (editor.castSample == "CastTarget" or NativeCastDetail(m, "enemyCastSpellTarget", 3, false))
    s.castTarget:SetShown(m.showCast and targetShown)
    local style = P.NameplatesPreviewDecor.CastPresentation(editor, s, m)
    P.NameplatesPreviewDecor.InterruptedCast(editor, s, m, style)
end

local function RenderNameText(editor, s, m)
    if m.skinDisabled then return end
    local Text, view = P.Suite.NameplateText, m.view
    s.nameFormatState = s.nameFormatState or {}
    local enemyPlayer = s.prefix == "enemy" and editor.enemyPlayer
    s.nameFormatState.sampleNPC = s.prefix == "enemy" and not enemyPlayer
    local look, scope = Text.Compile(view, s.prefix, m.scope), m.nameOnlyScope
    -- Show the cross-realm example only on player samples, including the overview.
    if m.player and not P.Suite.Client.isForever and not look.hideRealm then
        s.nameText:SetText(s.nameText:GetText() .. " (*)")
    end
    if m.scope == "friendly" then
        m.nameHasColor = (look.customColor or look.shared and look.colorPainter.NameColor)
            and Text.PaintColor(s.nameText, s.nameFormatState, look)
    elseif not m.npcWorldName then
        Text.Paint(s.nameText, s.nameFormatState, s.nameText:GetText(), look)
    elseif look.customColor then Text.PaintColor(s.nameText, s.nameFormatState, look) end
    if not scope or look.customColor then return end
    if enemyPlayer then
        local color = Get(m, "enemyPlateNameClassColor") and RAID_CLASS_COLORS.WARRIOR
        if color then s.nameText:SetTextColor(color.r, color.g, color.b, 1) end
        return
    end
    local r, g, b = P.RGB(m.healthColor)
    local byType = Get(m, scope .. "PlateNameTypeColor")
    local customColor = not byType and Text.CustomNameColor(look)
    if customColor then
        r, g, b = customColor.r, customColor.g, customColor.b
    elseif byType and scope == "friendlyNpc" then
        local red, green, blue, custom = P.Suite.NameplateExtensions.NameOnlyNPCColor(view, scope)
        if red and (custom or (r == 1 and g == 1 and b == 1)) then r, g, b = red, green, blue end
    elseif byType and not m.roleFillColor then
        if scope == "neutral" and Get(m, "enemyNeutralEnabled") ~= false then
            r, g, b = P.RGB(Get(m, "enemyNeutralColor"))
        elseif scope == "enemy" and m.descriptor and Get(m, "enemy" .. m.descriptor.key .. "Enabled") ~= false then
            r, g, b = P.RGB(Get(m, "enemy" .. m.descriptor.key .. "Color"))
        end
    end
    s.nameText:SetTextColor(r, g, b, 1)
end

-- The plate's states (NameplatesPreviewState): not the target by default, so
-- the plain border shows; the execute sample drops under the execute health.
local function SampleState(editor, s, m)
    local Is = State.Get
    s.state.target, s.state.focus = Is(editor, "target"), Is(editor, "focus")
    local health = s.baseHealth
    if Is(editor, "execute") and Get(m, "executePulseEnabled") then
        health = math.max(1, math.min(health, (Get(m, "executePulsePercent") or 20) - 2))
    end
    s.state.health = health
end

local function Render(editor, s)
    local shown = editor.sampleKind == s.prefix
    s.cell:SetShown(shown)
    if not shown and not s.static then return end
    local m = Metrics(editor, s, s.metrics)
    m.view, m.barSettings = State.View(m.scope), State.Bars(editor, m.scope)
    if not editor.showAll and editor.statusSample and editor.statusSample ~= "Level" then m.levelMode = nil end
    SampleState(editor, s, m)
    RenderFrames(editor, s, m)
    RenderSampleName(editor, s, m)
    RenderVisibility(editor, s, m)
    local bars, mouseover = m.barSettings, not m.skinDisabled and not m.namesOnly and State.Get(editor, "mouseover")
    Extras().Ring(editor, s, m, mouseover)
    local enabled, direction, _, hover = Style.NameplateShapeSettings(bars)
    local shaped = enabled and (s.prefix == "enemy" or type(direction) == "table")
        and not m.skinDisabled and not m.namesOnly and bars[s.prefix] or false
    Style.SetShapeSample(s.bar, s.border, shaped, s.progress, s.pattern, direction,
        s.back, s.nativeBorder, s.selectedBar, s.aggroFlash, s.deselectedOverlay)
    Extras().Dim(s, m)
    s.hoverSlantTarget = shaped and hover and s.border.mask or nil
    if s.highlight then s.hoverSlantMask = Style.ReplaceSlantedMask(s.highlight, s.hoverSlantMask, s.hoverSlantTarget) end
    P.NameplatesPreviewDecor.PaintHealthChrome(editor, s, m, not m.skinDisabled and m.barSettings.nativeHealthBackgroundTexture or "")
    P.NameplatesPreviewDecor.PaintLevel(editor, s, m, SetupNumber, Place)
    RenderHealth(editor, s, m)
    P.NameplatesPreviewDecor.PaintPattern(editor, s, m, mouseover)
    RenderTarget(editor, s, m)
    Markers.Render(editor, s, m)
    RenderFonts(s, m)
    m.availableNameWidth = P.NameplatesPreviewLayout.NameRoom(s, m)
    P.NameplatesPreviewLayout.RenderName(s, m, SetupNumber, Place)
    P.NameplatesPreviewLayout.PlaceHealthText(s, m, SetupOption, Place)
    RenderNameText(editor, s, m)
    P.NameplatesPreviewDecor.PaintMirroredHeader(s, m)
    RenderCastAndAuras(editor, s, m)
    RenderRaid(editor, s, m)
    if s.cast then RenderCastDetails(editor, s, m) end
    P.NameplatesPreviewDecor.Power(editor, s, m)
    P.NameplatesPreviewDecor.Paint(editor, s, m)
    P.NameplatesPreviewDecor.PaintStatus(editor, s, m)
    P.NameplatesPreviewDecor.ExtraText(editor, s, m)
    P.NameplatesAdvancedAuras.Render(editor, s, m)
    Extras().Paint(editor, s, m, mouseover)
    P.NameplatesPreviewLayout.SizeAuraIcons(s)
    P.NameplatesPreviewLayout.PrioritizeHandles(s)
end

local function SampleCell(parent, x)
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetSize(260, 124)
    cell:SetPoint("CENTER", parent, "CENTER", x, 0)
    return cell
end
local function Sample(editor, prefix, x, existingCell)
    local health = prefix == "enemy" and 53 or 100
    local s = { prefix = prefix, metrics = {}, static = editor.isGroupSample, baseHealth = health,
        state = { health = health, target = false, cast = true } }
    local cell = existingCell or SampleCell(editor.stage, x)
    editor.sampleCells[prefix], s.cell = cell, cell
    if not s.static then
        editor.samplesByPrefix = editor.samplesByPrefix or {}
        editor.samplesByPrefix[prefix] = s
    end
    BuildBar(editor, s, cell)
    BuildNameAndLevel(s, cell)
    BuildMarkers(editor, s, cell)
    -- Only display-only samples have a fixed casting role. Interactive plates can always start a cast.
    if not s.static or editor.castingSample then BuildCast(s, cell) end
    BuildAurasAndPower(editor, s, cell)
    BuildRaidAndDetails(s, cell)
    P.NameplatesPreviewDecor.Build(editor, s)
    BindElements(editor, s)
    P.Suite.PixelLayoutRegion(cell) -- Blizzard pixel layout for all of the above.
    editor.renderers[#editor.renderers + 1] = function() Render(editor, s) end
    return s
end
P.NameplatesPreview = { Sample = Sample, Render = Render, Metrics = Metrics }
function P.BuildNameplatesPreview(ctx, builder, sections, deferPaint)
    local editor = P.NameplatesEditor.Create(ctx, builder, sections)
    if not editor then return end
    editor.sampleCells = {}
    -- The overview uses its own plates. Reserve the cells, build interactive handles on the first detail visit.
    for _, kind in ipairs({ "enemy", "friendly" }) do
        local cell = SampleCell(editor.stage, 0)
        cell:Hide()
        editor.sampleCells[kind] = cell
    end
    function editor:EnsureSample(prefix)
        if not prefix or (self.samplesByPrefix and self.samplesByPrefix[prefix]) then return end
        Sample(self, prefix, 0, self.sampleCells and self.sampleCells[prefix])
    end
    P.BuildNameplatesAuraSamples(editor)
    if deferPaint ~= true then editor:Paint() end
    return editor
end
