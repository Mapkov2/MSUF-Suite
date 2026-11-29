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
local SIZE_SCALE = { [2] = { 0.75, 0.8 }, [3] = { 1, 1 },
    [4] = { 1.25, 1.25 }, [5] = { 1.4, 1.4 }, [6] = { 1.6, 1.6 } }
local Markers = P.NameplatesEditorMarkers

local function Get(id, key) return P.Get(id, key) end

local function NativeCastDetail(key, index, fallback)
    if Get(ID, "look") ~= 2 and Get(ID, "enemyCastDisplay") == 2 then
        return Get(ID, key)
    end
    return NativeBit("nameplateCastBarDisplay", index, fallback)
end

local function NativeToggle(key, cvar)
    local mode = Get(ID, "look") ~= 2 and Get(ID, key) or 1
    if mode ~= 1 then return mode == 2 end
    return Style.NativeToggle(cvar, false)
end

local function AuraScale()
    if Get(ID, "look") ~= 2 and Get(ID, "auraScaleMode") == 2 then
        return Get(ID, "auraScalePercent") / 100
    end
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

local function SetupToggle(key, fallback)
    local value = NamePlateSetupOptions[key]
    if P.Suite.Public(value) and type(value) == "boolean" then return value end
    return fallback
end

local function DebuffPadding()
    local configured = Get(ID, "auraDebuffPadding")
    if Get(ID, "look") ~= 2 and configured and configured >= 0 then return configured end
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

local function AuraGroup(parent, textures, reverse)
    local size, step = 22, 24
    local group = SampleRegion(parent, #textures * step - 2, size)
    group.icons = {}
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


local function PreviewFont(region, prefix, nativeSize, nativeOnly, health)
    if not nativeOnly then
        local size = P.Suite.NameplateText.PaintFont(
            region, P.S.Config(ID), prefix, nativeSize, NATIVE_TEXT_FONT, P.StylePreviewFont, health)
        if health or prefix:sub(-4) == "Cast" then
            local shared = P.Suite.NameplateText.Shared(P.S.Config(ID))
            local color = shared and shared.textColor
            if color then
                region:SetTextColor(color.r, color.g, color.b, color.a)
            else
                region:SetTextColor(1, 1, 1, 1)
            end
        end
        return size
    end
    P.StylePreviewFont(region, NATIVE_TEXT_FONT, nativeSize, "OUTLINE")
    region:SetShadowColor(0, 0, 0, 0)
    region:SetShadowOffset(0, 0)
    return nativeSize
end

local function Place(s, frame, point, owner, relative, x, y, key)
    frame:ClearAllPoints()
    if key and not s.metrics.skinDisabled then
        x = x + Get(ID, s.prefix .. key .. "OffsetX")
        y = y + Get(ID, s.prefix .. key .. "OffsetY")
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
    s.back = Fill(bar, "BACKGROUND")
    s.back:SetAllPoints(bar)
    s.back:SetDrawLayer("BACKGROUND", 1)
    s.nativeBorder = bar:CreateTexture(nil, "BACKGROUND")
    s.progress = Fill(bar, "ARTWORK")
    s.progress:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    s.progress:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    s.progress:SetWidth(100)
    Tint(s.progress, prefix == "enemy" and "c64b52" or "52a873")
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
        Tr(s.prefix == "enemy" and "Enemy %s marker" or "Friendly %s marker"):format(Tr(kind)), keyX, keyY, s.prefix)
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

local function BuildAurasAndPower(s, cell)
    s.auras = AuraGroup(cell, AURA_SAMPLES.debuffs)
    s.buffs = AuraGroup(cell, AURA_SAMPLES.buffs, true)
    s.control = AuraGroup(cell, AURA_SAMPLES.control)
    s.softTarget = SampleRegion(cell, 24, 24)
    local softIcon = Fill(s.softTarget, "ARTWORK")
    softIcon:SetSize(14, 14)
    softIcon:SetPoint("CENTER", s.softTarget, "CENTER")
    Tint(softIcon, "67c7ff")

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
    -- Joined labels cannot be looked up, so the side is a translated format.
    local side = Tr(prefix == "enemy" and "Enemy %s" or "Friendly %s")
    for _, element in ipairs(Style.Elements) do
        editor:Bind(regions[element.key], prefix .. "." .. element.key, side:format(Tr(element.label)),
            prefix .. element.key .. "OffsetX", prefix .. element.key .. "OffsetY",
            prefix == "enemy" and element.section or (element.section == "auras" or element.section == "signals")
                and element.section or "friendly")
    end
    Markers.BindTarget(editor, s)
end

-- Match the loaded Blizzard layout. Forever loads the Camelot constants and
-- level frame, which reserve space on the right. m is the sample's reused
-- metrics table.
local function Metrics(editor, s, m)
    local prefix = s.prefix
    m.skinDisabled = Get(ID, "enabled") == false
        or not P.Suite.NameplateExtensions.SkinEnabled(P.S.Config(ID), editor.scope or prefix)
    local selectedStyle = Get(ID, "nativeStyle")
    m.style = Style.NativeStyleValue(selectedStyle)
    m.classic = Style.ClassicNativePlate(selectedStyle)
    m.forever = P.Suite.Client.isForever
    local sizeScale = SIZE_SCALE[Get(ID, "nativeSize")] or SIZE_SCALE[3]
    if m.classic and Get(ID, "nativeSize") == 2 then sizeScale = { 0.8, 0.8 } end
    m.horizontal = SetupNumber("horizontalScale", sizeScale[1])
    m.vertical = SetupNumber("verticalScale", sizeScale[2])
    m.classificationScale = SetupNumber("classificationScale", m.horizontal)
    local inset = SetupNumber("insetWidth", 12 * m.horizontal)
    m.friendlyNPC = prefix == "friendly" and editor.friendlyElite
    m.npcWorldName = m.friendlyNPC and Get(ID, "friendlyNPCs") == 4
    local friendlyDisplay = Get(ID, "friendlyNamesOnly")
    m.groupOnly = not m.skinDisabled and prefix == "friendly" and not m.friendlyNPC
        and not editor.editFullPlate and friendlyDisplay == 3
    local scope = m.friendlyNPC and "friendlyNpc" or prefix == "enemy" and editor.scope == "neutral" and "neutral" or prefix
    m.scope = scope
    m.nameOnlyScope = not (m.skinDisabled or editor.editFullPlate)
        and P.Suite.NameplateExtensions.CustomNameOnly(P.S.Config(ID), scope, true) and scope or nil
    m.namesOnly = m.npcWorldName or m.nameOnlyScope ~= nil or prefix == "friendly" and not m.friendlyNPC and not editor.editFullPlate
        and (friendlyDisplay == 2 or friendlyDisplay == 3 or friendlyDisplay == 1
            and Style.NativeToggle("nameplateShowOnlyNameForFriendlyPlayerUnits", false))
    m.nativeLevel = m.forever and not m.namesOnly
    m.levelMode = P.NameplatesPreviewDecor.LevelMode(editor, prefix, m.classic, m.namesOnly)
    m.nativeLevelWidth = m.nativeLevel and SetupNumber("playerLevelDiffWidth", 28 * m.classificationScale) or 0
    m.reserve = m.nativeLevel and m.nativeLevelWidth + 5 or 0
    local contentWidth = (m.classic and 152 or m.forever and 190 or 230) * m.horizontal - 2 * inset
    local geometry = not m.skinDisabled and Get(ID, "look") ~= 2 and Get(ID, prefix) and Get(ID, "barGeometry") or 1
    local totalWidth, uniformHealth, uniformCast, uniformIcon = Style.BarDimensions(geometry, selectedStyle, m.horizontal, m.vertical)
    if totalWidth then contentWidth, m.reserve = totalWidth - 2 * inset, 0 end
    m.classicInset = m.classic and 24.25 * m.horizontal or 0
    local kind = m.friendlyNPC and "friendlyNpc" or editor.scope == "neutral" and "neutralNpc"
    m.widthDelta, m.heightDelta = P.Suite.NameplateExtensions.HealthDimensions(P.S.Config(ID), prefix, kind)
    if m.skinDisabled then m.widthDelta, m.heightDelta = 0, 0 end
    m.barWidth = contentWidth - m.reserve - m.classicInset + m.widthDelta
    local castEnabled = not m.skinDisabled and Get(ID, "look") ~= 2 and Get(ID, prefix)
    m.castBaseWidth = contentWidth - m.classicInset
    m.castWidth = Style.CastWidth(m.castBaseWidth, m.barWidth, castEnabled and Get(ID, prefix .. "CastWidthMode"),
        Get(ID, prefix .. "CastManualWidth") or 160, castEnabled and Get(ID, prefix .. "CastWidthDelta") or 0)
    m.castWidthDelta = m.castWidth - m.castBaseWidth
    m.healthX = -m.reserve / 2 - (m.classic and 8.625 * m.horizontal or 0) - m.widthDelta / 2
    m.castX = m.classic and 8.625 * m.horizontal or 0
    local style = m.style
    local healthHeight = m.classic and 10 or (style == 0 or style == 2 or style == 3) and 20 or m.forever and 13 or 10
    m.nativeBarHeight = uniformHealth or SetupNumber("healthBarHeight", healthHeight * m.vertical)
    local nativeCastHeight = (style == 2 or style == 4) and 16 or m.classic and 10 or m.forever and 6 or 10
    local castBaseHeight = uniformCast or SetupNumber("castBarHeight", nativeCastHeight * m.vertical)
    local iconHeight = uniformIcon or SetupNumber("castIconHeight", (m.classic and 14 or 12) * m.vertical)
    local iconWidth = uniformIcon or SetupNumber("castIconWidth", iconHeight)
    m.castHeight, m.iconWidth, m.iconHeight = Style.CastDimensions(
        castEnabled and Get(ID, prefix .. "CastHeight"), castEnabled and Get(ID, prefix .. "CastIconSize"),
        castBaseHeight, iconWidth, iconHeight)
    m.classicCast = SetupToggle("useClassicCastBar", m.classic)
    m.castInside = SetupToggle("spellNameInsideCastBar", style == 2 or style == 4)
    local fallbackAnchor = m.classic and 3 or (style == 0 or style == 2) and 1 or 2
    m.nameAnchor = SetupNumber("unitNameAnchorStyle", fallbackAnchor)
    m.nameSpacing = SetupNumber("healthBarToNameAboveSpacing", (m.classic and 4 or 2) * m.vertical)
    m.castSpacing = SetupNumber("castBarToHealthBarSpacing", (m.classic and 4 or 2) * m.vertical)
    return m
end

-- Bar and cast frame geometry, and the sample's enemy type for this render.
local function RenderFrames(editor, s, m)
    local prefix, bar, cell = s.prefix, s.bar, s.cell
    local barHeight = m.nativeBarHeight + m.heightDelta
    bar:SetSize(m.barWidth, barHeight)
    bar._npNativeWidth, bar._npNativeHeight = m.barWidth - m.widthDelta, m.nativeBarHeight
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", cell, "CENTER", m.healthX + Get(ID, prefix .. "HealthOffsetX"),
        -4 + m.heightDelta / 2 + Get(ID, prefix .. "HealthOffsetY"))
    s.cast:SetSize(m.castWidth, m.castHeight)
    s.cast._npNativeWidth = m.castBaseWidth
    s.castName:SetWidth(m.castWidth)
    m.availableNameWidth = math.max(20, m.barWidth - math.min(88, m.barWidth * .45))
    P.NameplatesPreviewDecor.ApplySampleOpacity(editor, s, m)
    local savedRole = prefix == "enemy" and Get(ID, "enemyPreviewRole") or nil
    if prefix == "enemy" and editor.scope ~= "neutral" and editor.previewRole and editor.previewRoleSource ~= savedRole then
        editor.previewRole, editor.sampleScenario = nil, nil
    end
    m.role = prefix == "enemy" and not editor.enemyPlayer and (editor.questSample and 5 or editor.previewRole or savedRole) or nil
    m.descriptor = m.role and Style.Roles[m.role]
end

local function RenderTitle(editor, s, m)
    local prefix, descriptor = s.prefix, m.descriptor
    if descriptor then
        local title = editor.scope == "neutral" and "Neutral" or s.state.target and "ENEMY / TARGET" or "Enemy"
        s.title:SetText(Tr(title) .. " - " .. Tr(descriptor.label)
            .. (editor.raidMarked and " - " .. Tr("Raid marked") or ""))
        s.nameText:SetText(Tr(descriptor.sample))
    elseif prefix == "enemy" then
        s.title:SetText(s.state.target and Tr("ENEMY PLAYER / TARGET") or Tr("Enemy player"))
        P.SetTranslatedText(s.nameText, P.Suite.NameplateText.Sample("friendly"))
    end
    local visible = m.skinDisabled or Get(ID, "look") == 2 or Get(ID, prefix .. "NameVisible") ~= false or m.npcWorldName
        or editor.textSample == "Name"
    s.name:SetShown(visible and editor:LayerOn("name")
        and (editor.textSample == "Name" or not (m.groupOnly and editor.friendlyOutsider)))
    if prefix == "friendly" then
        s.title:SetText(Tr(m.friendlyNPC and "FRIENDLY / ELITE NPC"
            or editor.friendlyOutsider and "FRIENDLY / OUTSIDE GROUP" or "FRIENDLY / GROUP"))
        P.SetTranslatedText(s.nameText, m.friendlyNPC and Tr("Friendly Elite") or P.Suite.NameplateText.Sample("friendly"))
    end
end

local function RenderVisibility(editor, s, m)
    local prefix, namesOnly, friendlyNPC = s.prefix, m.namesOnly, m.friendlyNPC
    if m.skinDisabled then s.cell:Hide() end
    s.bar:SetShown(not namesOnly and editor:LayerOn("health"))
    local castMode = Get(ID, "look") == 2 and 1 or Get(ID, "enemyCastEnabled")
    local nativeCast = C_CVar.GetCVar("nameplateShowCastBars")
    s.cell.previewCastAllowed = not namesOnly and castMode ~= 3 and (castMode ~= 1 or not P.Suite.Public(nativeCast) or nativeCast ~= "0")
    if not s.static and prefix == editor.sampleKind and s.cell.previewCastAllowed then editor.forceCastDemo = nil end
    m.castDemo = prefix == editor.sampleKind and editor.forceCastDemo == true and not (s.static or editor.compact or namesOnly or m.skinDisabled)
    m.showCast = editor:LayerOn("cast") and ((editor.castSample and not m.npcWorldName and not m.nameOnlyScope)
        or (s.cell.previewCastAllowed or m.castDemo) and s.state.cast and editor.castingSample ~= false)
    s.cell.previewCastShown, s.cell.previewCastBlocked = m.showCast and not m.skinDisabled, m.skinDisabled or namesOnly or not s.state.cast
    s.cast:SetShown(m.showCast)
    local group = P.NameplatesEditorLayers.AuraGroup(editor, prefix)
    local model, config = P.Suite.NameplateAuraDisplay, P.S.Config(ID)
    local auraScale = AuraScale()
    local scope = model.Scope(prefix)
    local styled = not m.skinDisabled and config.look ~= 2 and config[prefix]
    for index, frame in ipairs({ s.buffs, s.auras, s.control }) do
        local key = model.Prefix(scope, model.NativeRows[index])
        frame:SetScale(auraScale * (styled and config[key .. "Scale"] or 100) / 100)
        frame:SetAlpha((styled and config[key .. "Alpha"] or 100) / 100)
        frame:SetFrameLevel(s.cell:GetFrameLevel() + (styled and config[key .. "Layer"] or 0) + 1)
    end
    s.auras:SetShown(not namesOnly and editor:LayerOn("auras")
        and (editor.auraSample == "Auras" or model.NativeShown(config, group, "Debuffs")))
    s.buffs:SetShown(not namesOnly and editor:LayerOn("buffs")
        and (editor.auraSample == "Buffs" or model.NativeShown(config, group, "Buffs")))
    s.control:SetShown(not namesOnly and editor:LayerOn("controlAura")
        and (editor.auraSample == "ControlAura" or model.NativeShown(config, group, "Control")))
end

local function RoleColorShown(editor, m)
    local role, inDungeon = m.role, editor.inDungeon
    local scopeColor = inDungeon and Get(ID, "enemyColorsInDungeons") or not inDungeon and Get(ID, "enemyColorsOutside")
    local kindColor = role and (role ~= 5 or Get(ID, "enemyQuestColors"))
    return kindColor and scopeColor and editor:LayerOn("roleFill") and Get(ID, "look") ~= 2
        and Get(ID, "enemyRoleColors")
        and (role == 12 and Get(ID, "enemyTankMode") or role ~= 12 and Get(ID, "enemy" .. m.descriptor.key .. "Enabled"))
end

local function RenderHealth(editor, s, m)
    local prefix = s.prefix
    P.NameplatesPreviewLayout.PlaceHealthText(s, m, SetupToggle, Place)
    local visible = m.skinDisabled or Get(ID, "look") == 2 or Get(ID, prefix .. "HealthTextVisible") ~= false
    Tint(s.back, Get(ID, prefix .. "BackdropColor"), (Get(ID, prefix .. "BackdropAlpha") or 100) / 100)
    s.back:SetShown(not m.skinDisabled and not s.healthBackgroundPath and Get(ID, "look") ~= 2 and editor:LayerOn("backdrop")
        and Get(ID, prefix .. "BackdropEnabled") and Get(ID, prefix .. "BackdropAlpha") > 0)
    local hex = prefix == "enemy" and "c64b52" or "52a873"
    m.roleFillColor = not m.skinDisabled and RoleColorShown(editor, m) and P.Suite.HostBridge.NameplateRoleHex(P.S.Config(ID), m.descriptor.key)
    hex = m.roleFillColor or hex
    m.healthColor = hex
    if prefix == "enemy" and not m.skinDisabled and Get(ID, "look") ~= 2 then
        hex = P.NameplatesAuraDraft.Color() or hex
    end
    local bars = m.barSettings
    local focusTexture = s.state.focus and bars.nativeFocusHealthFillTexture
    local fillKey = focusTexture and focusTexture ~= "" and focusTexture or bars.nativeHealthFillTexture
    P.NameplatesPreviewDecor.PaintHealthFill(s, hex, not m.skinDisabled and fillKey or nil, Tint)
    s.progress:SetWidth(m.barWidth * s.state.health / 100)
    P.NameplatesPreviewDecor.PaintHealthGradient(s, m)
    local customThreat = Get(ID, "look") ~= 2 and Get(ID, "threatSignalMode") == 2
    local flashOn = customThreat and Get(ID, "threatFlash")
        or not customThreat and NativeBit("nameplateThreatDisplay", 2, false)
    local highlightOn = customThreat and Get(ID, "threatHighlight")
        or not customThreat and NativeBit("nameplateThreatDisplay", 1, false)
    Tint(s.aggro, Get(ID, "threatHighlightColorEnabled") and Get(ID, "threatHighlightColor") or "ffe93a")
    Tint(s.aggroFlash, Get(ID, "threatFlashColorEnabled") and Get(ID, "threatFlashColor") or "ffff00", 0.24)
    local status = editor.statusSample
    local showAggro = editor:LayerOn("status") and (status == "Aggro"
        or not status and (editor.aggroSample or editor.allStatusSamples))
    s.aggro:SetShown(prefix == "enemy" and showAggro and editor:LayerOn("threatHighlight") and highlightOn)
    s.aggroFlash:SetShown(prefix == "enemy" and showAggro and editor:LayerOn("threatFlash") and flashOn)
    local mode = prefix == "enemy" and (Get(ID, "look") == 2 and 1 or Get(ID, "enemyTextMode")) or 2
    local health = s.state.health
    local showPercent = mode == 1 and NativeBit("nameplateInfoDisplay", 1, true) or mode == 2 or mode == 4
    local showValue = mode == 1 and NativeBit("nameplateInfoDisplay", 2, false) or mode == 3 or mode == 4
    s.value:SetText(showValue and (P.NameplatesPreviewLayout.HealthValue(health) .. (showPercent and " " .. health .. "%" or ""))
        or (showPercent and health .. "%" or ""))
    if editor.textSample == "HealthText" and not (showPercent or showValue) then s.value:SetText(health .. "%") end
    s.healthText:SetShown(not m.namesOnly and editor:LayerOn("healthText")
        and (editor.textSample == "HealthText" or visible and (showPercent or showValue)))
    local c = m.barSettings
    local styled = not m.skinDisabled and not m.namesOnly and Get(ID, "look") ~= 2 and Get(ID, prefix)
    local border = styled and editor:LayerOn("border") and Style.OutlineSize(c[prefix .. "OutlineMode"],
        c[prefix .. "BorderEnabled"], c[prefix .. "BorderSize"], c.hideHealthBarBorders)
    Style.PaintBorder(s.border, s.bar, s.highlightColor and s.highlightSize or border or 0,
        s.highlightColor or c[prefix .. "BorderColor"])
end

local function RenderHighlight(editor, s, m)
    local config, sample = m.barSettings, editor.highlightSample
    local plan = not m.skinDisabled and not m.namesOnly and config.look ~= 2 and config[s.prefix]
        and not Style.OutlineOff(config, s.prefix)
        and editor:LayerOn("health") and editor:LayerOn("highlightBorders") and Style.CompileHighlights(config, sample)
    local color, selected
    if plan and sample then
        color = editor:LayerOn(sample .. "Border") and plan[sample]
        selected = color and (sample == "target" or sample == "focus")
    elseif plan then
        color, selected = Style.HighlightColor(plan,
            s.state.target and editor:LayerOn("targetBorder"), s.state.focus and editor:LayerOn("focusBorder"),
            s.prefix == "enemy" and editor.scope ~= "neutral" and editor.aggroSample and editor:LayerOn("aggroBorder"), false)
    end
    s.customSelection = selected
    s.highlightColor, s.highlightSize = color, plan and plan.size
end

local function RenderTarget(editor, s, m)
    local level = s.level
    local rightGap = level:IsShown() and (m.levelMode == "badge" and m.forever and m.nativeLevelWidth + 5
        or m.levelMode == "classic" and SetupNumber("levelIconWidth", 15 * m.horizontal) + 4) or 0
    local leftGap = level:IsShown() and (m.levelMode == "number" and m.forever and level:GetWidth() + 4
        or m.levelMode == "badge" and not m.forever and level:GetWidth() + 4) or 0
    local status = editor.statusSample
    local all = editor.showAll and editor.targetSample ~= false
    local targeted = not (m.npcWorldName or m.nameOnlyScope) and editor:LayerOn("target") and (all or not status or status == "target")
        and (all or s.state.target or status == "target" or editor.allStatusSamples)
    local ghosts = not s.static and not editor.compact and editor.showInactive ~= false and not m.skinDisabled and not m.namesOnly
    Markers.PaintTarget(s, not m.skinDisabled and targeted, rightGap, leftGap, editor.statusOffsetSample, m.barSettings, ghosts)
end

local function RenderMarkers(editor, s, m)
    local prefix = s.prefix
    for i = 1, #s.markers do
        local marker = s.markers[i]
        local size = Get(ID, marker.size)
        marker.handle:SetSize(size, size)
        Style.PlaceMarker(marker.handle, s.bar, marker.kind, Get(ID, marker.x), Get(ID, marker.y),
            Get(ID, prefix .. (marker.kind == "elite" and "EliteMarkerAnchor" or "QuestMarkerAnchor")))
        Style.PaintMarker(marker.icon, marker.kind, size, Get(ID, marker.color), m.role == 4 and "boss" or "elite")
        local status = editor.statusSample
        marker.handle:SetShown(not (m.skinDisabled or m.npcWorldName or m.nameOnlyScope) and editor:LayerOn(marker.kind .. "Marker")
            and Get(ID, "look") ~= 2
            and (Get(ID, marker.enabledKey) or editor.statusOffsetSample == marker.kind)
            and (editor.showAll or not status or status == marker.kind) and (status == marker.kind or editor.showAll
                or editor.allStatusSamples == true or prefix == "friendly" and m.friendlyNPC or marker.roles[m.role] == true))
        marker.handle:EnableMouse(not s.static)
        marker.back:Hide()
    end
end

local function RenderFonts(s, m)
    local prefix = s.prefix
    local nativeNameSize = SetupNumber("healthBarFontHeight", (m.classic and 10 or m.forever and 14 or 12) * m.vertical)
    local nativeCastSize = SetupNumber("castBarFontHeight", 10 * m.vertical)
    PreviewFont(s.nameText, prefix, nativeNameSize, m.npcWorldName or m.skinDisabled)
    local castSize = PreviewFont(s.castText, prefix .. "Cast", nativeCastSize, m.skinDisabled)
    PreviewFont(s.castTimeText, prefix .. "Cast", nativeCastSize, m.skinDisabled)
    PreviewFont(s.castTargetText, prefix .. "Cast", nativeCastSize, m.skinDisabled)
    if not m.classicCast then s.castName:SetHeight(math.max(14, castSize)) end
    s.castTime:SetHeight(math.max(14, P.NameplatesPreviewDecor.CastTimeSize(s, castSize)))
    s.castTarget:SetHeight(math.max(14, castSize))
    local healthSize = PreviewFont(s.value, prefix, nativeNameSize, m.skinDisabled, true)
    s.healthText:SetHeight(math.max(18, healthSize))
end
local function CastText(s, m)
    local cast, text = s.cast, s.castName
    if m.classicCast then
        Place(s, text, "TOPLEFT", cast, "TOPLEFT", 0, -m.vertical, "CastText")
        text:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", not m.skinDisabled and Get(ID, s.prefix .. "CastTextOffsetX") or 0,
            -m.vertical + (not m.skinDisabled and Get(ID, s.prefix .. "CastTextOffsetY") or 0))
    else
        Place(s, text, "LEFT", cast, m.castInside and "LEFT" or "BOTTOMLEFT",
            m.iconWidth + 2, m.castInside and 0 or -m.iconHeight / 2, "CastText")
    end
end

local function RenderCastAndAuras(editor, s, m)
    local prefix, cast = s.prefix, s.cast
    local spellShown = editor:LayerOn("castText")
        and (editor.castSample == "CastText" or NativeCastDetail("enemyCastSpellName", 1, true))
    s.castName:SetShown(m.showCast and spellShown)
    -- Blizzard anchors the castbar to the plate, not the movable health container.
    Place(s, cast, "TOP", s.cell, "CENTER", m.castX, -4 - m.nativeBarHeight / 2 - m.castSpacing, "Cast")
    CastText(s, m)
    Place(s, s.castTime, "LEFT", cast, "RIGHT", 4, 0, "CastTime")
    local elapsed = Get(ID, prefix .. "CastTimeFormat") == 2
    s.castTime:SetWidth(elapsed and 90 or 38)
    s.castTime:SetShown(m.showCast and not m.skinDisabled and editor:LayerOn("castTime")
        and (m.castDemo or editor.castSample == "CastTime" or Get(ID, "look") ~= 2 and Get(ID, prefix .. "CastTimeEnabled")))
    P.NameplatesPreviewLayout.PaintCastTime(s, m.showCast == true and not (s.static or editor.compact or editor.castSample), elapsed)
    -- DebuffListFrame starts at HealthBarsContainer.LEFT, with its bottom above the bar or name.
    -- Suite compensates for the name offset independently at runtime.
    Place(s, s.auras, "BOTTOMLEFT", s.bar, "TOPLEFT", m.classic and -3.5 * m.horizontal or 0,
        DebuffPadding() + (m.nameAnchor == 1 and 0 or m.nameSpacing + s.name:GetHeight()), "Auras")
    Place(s, s.buffs, "RIGHT", s.classificationBase, "LEFT", -5, 0, "Buffs")
    Place(s, s.control, "LEFT", s.bar, "RIGHT", 5 + m.reserve + (m.classic and 20.75 * m.horizontal or 0), 0,
        "ControlAura")
    -- Blizzard anchors this to the nameplate root, independently of a
    -- dragged health container.
    Place(s, s.softTarget, "BOTTOM", s.cell, "CENTER", 0, 34, "SoftTarget")
    local softKind = prefix == "enemy" and (editor.softInteract and "Interact" or "Enemy") or "Friend"
    local status = editor.statusSample
    local softTargetOn = NativeToggle("softTargetIconGate", "SoftTargetNameplateSize")
        and NativeToggle("softTarget" .. softKind, "SoftTargetIcon" .. softKind)
    local softSample = status == "SoftTarget" or editor.showAll or not status and (editor.softTargetSample or editor.allStatusSamples)
    s.softTarget:SetShown(not m.npcWorldName and editor:LayerOn("softTarget") and softSample
        and (softTargetOn or editor.statusOffsetSample == "SoftTarget"))
end

local function RenderRaid(editor, s, m)
    local prefix, raid = s.prefix, s.raid
    local styled = not m.skinDisabled and Get(ID, "look") ~= 2 and Get(ID, prefix)
    P.NameplatesPreviewDecor.PlaceRaid(s, m, styled, Get, Place)
    local status = editor.statusSample
    local marked = status == "RaidIcon" or editor.showAll and editor.raidMarked ~= false or not status and (editor.allStatusSamples or editor.raidMarked)
    local index = editor.raidMarked and editor.raidIndex or 8
    s.raidTexture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index)
    raid:SetShown(not (m.npcWorldName or m.nameOnlyScope) and editor:LayerOn("raidIcon") and marked
        and (not styled or Get(ID, prefix .. "RaidIcon") or editor.statusOffsetSample == "RaidIcon"))
    local size = styled and Get(ID, prefix .. "RaidIconSize") or 22
    raid:SetSize(marked and size or 0, size)
    raid.previewGhostWidth = size
    s.classificationBase:ClearAllPoints()
    s.classificationBase:SetPoint("RIGHT", raid, "LEFT", 0, 0)
    Place(s, s.classification, "CENTER", s.classificationBase, "CENTER",
        -Get(ID, prefix .. "RaidIconOffsetX"), -Get(ID, prefix .. "RaidIconOffsetY"), "Classification")
    local role = m.role
    if role == 3 then s.nativeElite:SetAtlas("UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star")
    else s.nativeElite:SetAtlas("nameplates-icon-elite-gold") end
    local rarityMode = Get(ID, "look") == 2 and 1 or Get(ID, "enemyRarityIcon")
    local showRarity = rarityMode == 2 or rarityMode == 1 and NativeBit("nameplateInfoDisplay", 3, true)
    local classificationSample = status == "Classification" or editor.showAll
        or not status and (editor.allStatusSamples or prefix == "enemy" and (role == 3 or role == 4) or m.friendlyNPC)
    local showClassification = classificationSample and not (m.npcWorldName or m.nameOnlyScope) and (editor.showAll or not marked)
        and editor:LayerOn("classification") and (showRarity or editor.statusOffsetSample == "Classification")
    s.classification:SetShown(showClassification)
    s.classificationBase:SetWidth(showClassification and 20 or 0) -- Blizzard ClassificationFrame collapsesLayout.
end
local function RenderCastDetails(editor, s, m)
    local cast = s.cast
    s.castIcon:SetSize(m.iconWidth, m.iconHeight)
    if m.classicCast then
        local border = SetupNumber("castBarBorderWidth", 128 * m.horizontal) + m.castWidthDelta
        Place(s, s.castIcon, "CENTER", cast, "LEFT", (m.castWidth - border) / 2 + 2.875 * m.horizontal,
            -.5 * m.vertical, "CastIcon")
        s.shield:SetSize(0, 0)
        Place(s, s.shield, "TOPLEFT", cast, "TOPLEFT", -20 * m.horizontal, 11 * m.vertical, "CastShield")
        s.shield:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", 13 * m.horizontal + Get(ID, s.prefix .. "CastShieldOffsetX"),
            -13 * m.vertical + Get(ID, s.prefix .. "CastShieldOffsetY"))
    else
        local relative = m.castInside and "LEFT" or "BOTTOMLEFT"
        Place(s, s.castIcon, m.castInside and "LEFT" or "TOPLEFT", cast, relative, 0, 0, "CastIcon")
        s.shield:SetSize(SetupNumber("castBarShieldWidth", m.iconWidth), SetupNumber("castBarShieldHeight", m.iconHeight))
        Place(s, s.shield, "RIGHT", cast, relative, m.iconWidth, m.castInside and 0 or -m.iconHeight / 2, "CastShield")
    end
    s.shield:SetShown(m.showCast and editor:LayerOn("castShield") and (editor.castSample == "CastShield" or editor.uninterruptible
        or editor.showAll and editor.uninterruptible ~= false))
    s.castIcon:SetShown(m.showCast and editor:LayerOn("castIcon") and (editor.castSample == "CastIcon"
        or (not editor.uninterruptible or m.classicCast) and NativeCastDetail("enemyCastSpellIcon", 2, false)))
    Place(s, s.castTarget, "TOPRIGHT", cast, "BOTTOMRIGHT", 0, -1, "CastTarget")
    local targetShown = editor:LayerOn("castTarget")
        and (editor.castSample == "CastTarget" or NativeCastDetail("enemyCastSpellTarget", 3, false))
    s.castTarget:SetShown(m.showCast and targetShown)
    P.NameplatesPreviewDecor.CastIcon(s, Place, Get)
    P.NameplatesPreviewDecor.CastPresentation(editor, s, m, Get)
    P.NameplatesPreviewDecor.InterruptedCast(editor, s, m, Get)
end

local function RenderNameText(editor, s, m)
    if m.skinDisabled then return end
    local Text, config = P.Suite.NameplateText, P.S.Config(ID)
    s.nameFormatState = s.nameFormatState or {}
    local enemyPlayer = s.prefix == "enemy" and editor.enemyPlayer
    s.nameFormatState.sampleNPC = s.prefix == "enemy" and not enemyPlayer
    local look = Text.Compile(config, s.prefix, m.scope)
    if m.npcWorldName then
        if look.customColor then Text.PaintColor(s.nameText, s.nameFormatState, look) end
    else
        Text.Paint(s.nameText, s.nameFormatState, s.nameText:GetText(), look)
    end
    local scope = m.nameOnlyScope
    if not scope or look.customColor then return end
    if enemyPlayer then
        local color = Get(ID, "enemyPlateNameClassColor") and RAID_CLASS_COLORS and RAID_CLASS_COLORS.WARRIOR
        if color then s.nameText:SetTextColor(color.r, color.g, color.b, 1) end
        return
    end
    local r, g, b = P.RGB(m.healthColor)
    local byType = Get(ID, scope .. "PlateNameTypeColor")
    local customColor = not byType and Text.CustomNameColor(look)
    if customColor then
        r, g, b = customColor.r, customColor.g, customColor.b
    elseif byType and scope == "friendlyNpc" then
        local red, green, blue, custom = P.Suite.NameplateExtensions.NameOnlyNPCColor(config, scope)
        if red and (custom or (r == 1 and g == 1 and b == 1)) then r, g, b = red, green, blue end
    elseif byType and not m.roleFillColor then
        if scope == "neutral" and Get(ID, "enemyNeutralEnabled") ~= false then
            r, g, b = P.RGB(Get(ID, "enemyNeutralColor"))
        elseif scope == "enemy" and m.descriptor and Get(ID, "enemy" .. m.descriptor.key .. "Enabled") ~= false then
            r, g, b = P.RGB(Get(ID, "enemy" .. m.descriptor.key .. "Color"))
        end
    end
    s.nameText:SetTextColor(r, g, b, 1)
end

local function Render(editor, s)
    s.cell:SetShown(editor.sampleKind == s.prefix)
    s.title:SetShown(editor:LayerOn("guides"))
    local m = Metrics(editor, s, s.metrics)
    m.barSettings = Style.ScopeBars(editor.barSettings or P.S.Config(ID), m.scope)
    if not editor.showAll and editor.statusSample and editor.statusSample ~= "Level" then m.levelMode = nil end
    local sample = editor.highlightSample
    local normalSelection = not sample or sample == "aggro"
    s.state.target = sample == "target" or normalSelection
        and (editor.targetSample == true or s.prefix == "enemy" and editor.targetSample ~= false)
    s.state.focus = sample == "focus" or normalSelection and editor.focusSample == true
    RenderFrames(editor, s, m)
    RenderTitle(editor, s, m)
    RenderVisibility(editor, s, m)
    P.NameplatesPreviewLayout.RenderName(s, m, Get, SetupNumber, Place)
    RenderHighlight(editor, s, m)
    local bars = m.barSettings
    local enabled, direction, _, hover = Style.NameplateShapeSettings(bars)
    local shaped = enabled and (s.prefix == "enemy" or type(direction) == "table")
        and not m.skinDisabled and not m.namesOnly and bars[s.prefix] or false
    Style.SetShapeSample(s.bar, s.border, shaped, s.progress, s.pattern, direction,
        s.back, s.nativeBorder, s.selectedBar, s.aggroFlash)
    s.hoverSlantTarget = shaped and hover and s.border.mask or nil
    if s.highlight then s.hoverSlantMask = Style.ReplaceSlantedMask(s.highlight, s.hoverSlantMask, s.hoverSlantTarget) end
    P.NameplatesPreviewDecor.PaintHealthChrome(editor, s, m, not m.skinDisabled and m.barSettings.nativeHealthBackgroundTexture or "")
    P.NameplatesPreviewDecor.PaintLevel(editor, s, m, SetupNumber, Place)
    RenderHealth(editor, s, m)
    P.NameplatesPreviewDecor.PaintPattern(editor, s, m)
    RenderTarget(editor, s, m)
    RenderMarkers(editor, s, m)
    RenderFonts(s, m)
    RenderNameText(editor, s, m)
    P.NameplatesPreviewDecor.PaintMirroredHeader(s, m, Get, P.S.Config(ID))
    RenderCastAndAuras(editor, s, m)
    RenderRaid(editor, s, m)
    RenderCastDetails(editor, s, m)
    P.NameplatesPreviewDecor.Power(editor, s, m)
    P.NameplatesPreviewDecor.Paint(editor, s, m)
    if Style.Status then P.NameplatesPreviewDecor.PaintStatus(editor, s, m, Get) end
    P.NameplatesPreviewDecor.ExtraText(editor, s, m)
    P.NameplatesAdvancedAuras.Render(editor, s, m)
    P.NameplatesPreviewDecor.FilterAuras(s)
    P.NameplatesPreviewLayout.PrioritizeHandles(s)
end

local function Sample(editor, prefix, x)
    local s = { prefix = prefix, metrics = {}, static = editor.isGroupSample,
        state = { health = prefix == "enemy" and 53 or 100, target = prefix == "enemy", cast = true } }
    local cell = CreateFrame("Frame", nil, editor.stage)
    cell:SetSize(260, 124)
    cell:SetPoint("CENTER", editor.stage, "CENTER", x, 0)
    editor.sampleCells[prefix], s.cell = cell, cell
    s.title = Text(cell, prefix == "enemy" and Tr("ENEMY / TARGET") or Tr("FRIENDLY"), 10, { 0.7, 0.75, 0.8 })
    s.title:SetPoint("TOP", cell, "TOP", 0, 0)
    BuildBar(editor, s, cell)
    BuildNameAndLevel(s, cell)
    BuildMarkers(editor, s, cell)
    BuildCast(s, cell)
    BuildAurasAndPower(s, cell)
    BuildRaidAndDetails(s, cell)
    P.NameplatesPreviewDecor.Build(editor, s)
    BindElements(editor, s)
    if P.Suite.PixelLayoutRegion then P.Suite.PixelLayoutRegion(cell) end -- Blizzard pixel layout for all of the above.
    editor.renderers[#editor.renderers + 1] = function() Render(editor, s) end
    return s
end

P.NameplatesPreview = { Sample = Sample, Render = Render, Metrics = Metrics }

function P.BuildNameplatesPreview(ctx, builder, sections)
    local editor = P.NameplatesEditor.Create(ctx, builder, sections)
    if not editor then return end
    editor.sampleCells = {}
    Sample(editor, "enemy", 0)
    Sample(editor, "friendly", 0)
    P.BuildNameplatesAuraSamples(editor)
    editor:Paint()
    return editor
end
