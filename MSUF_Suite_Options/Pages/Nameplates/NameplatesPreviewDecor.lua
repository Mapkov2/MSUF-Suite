local _, P = ...
local Style, PixelLayoutRegion = P.Suite.NameplateStyle, P.Suite.PixelLayoutRegion or function(region) return region end
local Draw = Style.Decor
local Preview = {}
P.NameplatesPreviewDecor = Preview
local ID = "nameplates"
local X = P.Suite.NameplateExtensions
local State = P.NameplatesPreviewState
-- A setting of the plate type a sample draws as (m: the sample's metrics).
local Get = State.Value
local TEXT_SAMPLES = { [6] = "85%", [7] = "+1500", [8] = "70 / 100", [9] = "2400" }
function Preview.ExtraTextSample(source, scope, key, metrics)
    local format = X.TextFormat(scope, source)
    if format then return format.samples[(metrics and Get(metrics, key .. "Format") or P.Get(ID, key .. "Format")) or 1] end
    return TEXT_SAMPLES[source] or P.Tr(source == X.NPCTitleSource and "Innkeeper" or X.TextIndicators[source].label)
end
local function ExtraTextFrame(editor, sample, scope, item, key)
    local frame = CreateFrame(sample.static and "Frame" or "Button", nil, sample.cell)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetAllPoints(frame)
    if not sample.static then
        frame._npSetting = key
        editor:Bind(frame, scope .. "." .. item.element, P.Tr(item.label),
            key .. "X", key .. "Y", scope .. "Markers")
    end
    return { frame = PixelLayoutRegion(frame), label = label }
end
function Preview.ExtraText(editor, sample, metrics)
    local scope = metrics.scope
    if sample.extraTextScope ~= scope then
        for _, visual in pairs(sample.extraText or {}) do visual.frame:Hide() end
        sample.extraTextScope = scope
        sample.extraTextByScope = sample.extraTextByScope or {}
        sample.extraText = sample.extraTextByScope[scope]
    end
    local labels = sample.extraText
    local shown = sample.prefix == editor.sampleKind and not (metrics.skinDisabled or metrics.npcWorldName)
        and Get(metrics, "look") ~= 2 and Get(metrics, sample.prefix)
    local npc = scope == "friendlyNpc" or scope == "neutral" or scope == "enemy" and not editor.enemyPlayer
    for source = X.FirstTextSource, X.LastTextSource do
        local item = X.TextIndicators[source]
        local key = X.TextKey(scope, source)
        local selected = editor.statusSample == item.element
        local title = source == X.NPCTitleSource
        local subtitle = title and metrics.nameOnlyScope
        local layer = subtitle and "name" or not metrics.namesOnly and "status"
        local visual = labels and labels[source]
        local placed = shown and (not title or npc) and layer and editor:LayerOn(layer) and editor:LayerOn(item.element)
        local on = placed and (selected or (editor.showAll or not editor.statusSample) and Get(metrics, key))
        if on then
            if not visual then
                labels = labels or {}
                visual = ExtraTextFrame(editor, sample, scope, item, key)
                labels[source], sample.extraText, sample.extraTextByScope[scope] = visual, labels, labels
            end
            local frame, label = visual.frame, visual.label
            local anchor = subtitle and X.NPCSubtitlePoint or X.TextPoints[Get(metrics, key .. "Anchor")] or X.TextPoints[1]
            local owner = anchor[2] == "name" and sample.name or sample.bar
            frame:ClearAllPoints()
            frame:SetPoint(anchor[1], owner, anchor[3], anchor[4] + Get(metrics, key .. "X"), anchor[5] + Get(metrics, key .. "Y"))
            local size = Get(metrics, key .. "Size")
            P.Suite.NameplateText.PaintLabel(label, metrics.view, sample.prefix, size, true)
            label:SetTextColor(P.RGB(Get(metrics, key .. "Color")))
            P.SetTranslatedText(label, Preview.ExtraTextSample(source, scope, key, metrics))
            frame:SetSize(math.max(size, label:GetStringWidth() + 4), size + 4)
            local level = item.layer and sample.bar:GetParent():GetFrameLevel() + Get(metrics, key .. "Layer")
            frame:SetFrameLevel(level or owner:GetFrameLevel() + 1)
            frame:SetAlpha(metrics.opacity and metrics.opacity.text or 1)
            frame:SetShown(on and true or false)
        elseif visual then
            visual.frame:Hide()
        end
    end
end
local function Styled(prefix, scope)
    local view = State.View(scope)
    return view.look ~= 2 and view[prefix]
end
function Preview.LevelMode(editor, prefix, classic, namesOnly)
    local forever = P.Suite.Client.isForever
    local badge = forever == true
    local otherPlayer = prefix == "enemy" and editor.enemyPlayer
        or prefix == "friendly" and editor.friendlyOutsider and not editor.friendlyElite
    if not forever and not classic and otherPlayer then
        local active = C_GameRules.IsGameRuleActive(Enum.GameRule.PlayerNameplateDifficultyIcon)
        badge = P.Suite.Public(active) and active == true
    end
    local scope = State.SampleScope(editor, prefix)
    local enabled = State.Setting(scope, prefix .. "LevelEnabled") or editor.statusOffsetSample == "Level"
    return Style.LevelMode(forever, classic, Styled(prefix, scope), enabled,
        forever and State.Setting(scope, "levelAppearance"), badge, namesOnly)
end
local function OutlineOff(s, m, bars)
    local nativeOverride = not m.skinDisabled and bars.look == 2 and bars.barsOverride
    return bars.hideHealthBarBorders or (Styled(s.prefix, m.scope) or nativeOverride) and Style.OutlineOff(bars, s.prefix)
end

local function PaintSelection(s, m, texture, visible, badge)
    local mode = Styled(s.prefix, m.scope) and Get(m, "selectionBorder") or 1
    local target, focus = s.state.target, s.state.focus
    local off = OutlineOff(s, m, m.barSettings)
    local hidden = target and not m.skinDisabled and m.barSettings.look ~= 2 and m.barSettings.hideTargetBorder
    texture:SetShown(visible and not s.customSelection and not hidden and not off and mode ~= 3 and (target or focus == true))
    if mode == 2 then
        texture:SetVertexColor(P.RGB(Get(m, target and "selectionTargetColor" or "selectionFocusColor")))
    else
        local color
        if badge then
            color = NamePlateConstants[target and "TARGET_BORDER_COLOR" or "FOCUS_TARGET_BORDER_COLOR"]
        else
            color = target and NAMEPLATE_BORDER_TARGET_COLOR or NAMEPLATE_BORDER_FOCUS_TARGET_COLOR
        end
        if color then
            texture:SetVertexColor(color.r, color.g, color.b)
        else
            texture:SetVertexColor(1, 1, 1)
        end
    end
end

function Preview.ApplySampleOpacity(editor, s, m)
    local prefix, cell = s.prefix, s.cell
    local view, alpha = m.view, Get(m, prefix) and 1 or 0.4
    local kind = m.scope == "neutral" and "neutralNpc" or m.friendlyNPC and "friendlyNpc"
        or prefix == "enemy" and (editor.enemyPlayer and "enemyPlayer" or "enemyNpc") or "friendlyPlayer"
    kind = X.ContextKind(view, kind)
    if not m.skinDisabled and X.ContextEnabled(view, kind) then
        alpha = alpha * (view[kind .. "Opacity"] or 100) / 100
    end
    m.opacity = not m.skinDisabled and Styled(prefix, m.scope) and X.ReadOpacity(view, m.scope) or nil
    if m.opacity and editor.opacitySample == true then alpha = alpha * m.opacity.ooc end
    if m.opacity and m.opacity.pull and editor.opacitySample == "pull" and not editor.enemyPlayer
        and not s.state.target and not s.state.focus then alpha = alpha * m.opacity.pull end
    cell:SetAlpha(alpha)
end

function Preview.PaintOpacity(editor, s, m)
    local fade = m.opacity
    if fade or s.opacityPainted then
        s.progress:SetAlpha(fade and fade.health or 1)
        if s.healthGradient then Style.Gradient.SetAlpha(s.healthGradient, fade and fade.health or 1) end
        s.back:SetAlpha(fade and fade.background or 1)
        s.nativeBorder:SetAlpha(fade and fade.background or 1)
        s.healthText:SetAlpha(fade and fade.text or 1)
        local alpha = (s.castNameOpacity or 1) * (fade and fade.text or 1)
        if s.name:GetAlpha() ~= alpha then s.name:SetAlpha(alpha) end
    end
    s.opacityPainted = fade ~= nil
    if s.enemyPower and (fade or s.powerOpacityPainted) then
        s.enemyPower:GetStatusBarTexture():SetAlpha(fade and fade.power or 1)
        local gradient = s.enemyPower.powerGradient
        if gradient then Style.Gradient.SetAlpha(gradient, fade and fade.power or 1) end
        s.enemyPower.enemyPowerBackground:SetAlpha(fade and fade.powerBackground or 1)
        local trail = s.enemyPower.enemyPowerLoss
        if trail then trail.bar:SetAlpha(fade and fade.power or 1) end
        if s.enemyPower.enemyPowerText then s.enemyPower.enemyPowerText:SetAlpha(fade and fade.powerText or 1) end
        s.powerOpacityPainted = fade ~= nil
    end
    if editor.layerContext == "opacity" and not m.namesOnly and editor.sampleKind == s.prefix then
        if not s.absorbSample then
            s.absorbSample = PixelLayoutRegion(s.bar:CreateTexture(nil, "OVERLAY"))
            s.absorbSample:SetColorTexture(.5, .78, 1, .7)
        end
        local absorb = s.absorbSample
        absorb:ClearAllPoints()
        absorb:SetPoint("TOPLEFT", s.progress, "TOPRIGHT")
        absorb:SetPoint("BOTTOMLEFT", s.progress, "BOTTOMRIGHT")
        absorb:SetWidth(m.barWidth * .14)
        absorb:SetAlpha(fade and fade.prediction or 1)
        absorb:Show()
    elseif s.absorbSample then
        s.absorbSample:Hide()
    end
end

function Preview.PaintHealthGradient(s, m)
    local gradient = Style.Gradient
    if not gradient then return end
    local state = s.healthGradient
    local bars = m.barSettings
    local plan = not m.skinDisabled and not m.namesOnly and Styled(s.prefix, m.scope)
        and gradient.Plan(bars, "health", state and state.plan) or nil
    local mask = s.border and s.border.slanted and s.border.fillMask or nil
    gradient.SetMask(state, mask)
    s.healthGradient = gradient.Paint(s.bar, state, s.progress, plan, mask)
end
function Preview.PaintHealthFill(sample, hex, key, tint)
    if sample.healthFillKey == key and sample.healthFillColor == hex then return end
    sample.healthFillKey, sample.healthFillColor = key, hex
    local texture = sample.progress
    local path = P.Suite.ResolveTexture(key)
    if path then
        texture:SetTexture(path)
        local r, g, b = P.RGB(hex)
        texture:SetVertexColor(r, g, b, 1)
    else
        tint(texture, hex)
    end
end
local function PaintHealthBackground(s, classic, background)
    if s.healthBackground == background and s.healthBackgroundClassic == classic then return end
    s.healthBackground, s.healthBackgroundClassic = background, classic
    local art = s.nativeBorder
    if background then
        art:SetTexture(background)
        art:ClearTextureSlice()
        art:SetTexCoord(0, 1, 0, 1)
        art:SetDrawLayer("BACKGROUND")
        art:SetVertexColor(.16, .16, .16, 1)
    elseif classic then
        art:SetTexture("Interface\\Tooltips\\Nameplate-Border")
        art:SetTexCoord(0, 1, 0.5, 1)
        art:SetDrawLayer("ARTWORK", 1)
        art:SetVertexColor(1, 1, 1, 1)
    else
        art:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
        art:SetDrawLayer("BACKGROUND", 0)
        art:SetTexCoord(0, 1, 0, 1)
        art:SetVertexColor(1, 1, 1, 1)
    end
    local fit = background and not classic
    if fit or s.healthBackgroundFitted then Style.FitModernHealthBackground(art, fit) end
    s.healthBackgroundFitted = fit
end

function Preview.PaintHealthChrome(editor, s, m, key)
    local art, bar = s.nativeBorder, s.bar
    local bars = m.barSettings
    if not m.skinDisabled and Styled(s.prefix, m.scope) and Style.UsesNativeOutline(bars, s.prefix) then key = "" end
    if s.healthBackgroundKey ~= key then
        s.healthBackgroundKey = key
        s.healthBackgroundPath = key and key ~= "" and P.Suite.ResolveTexture(key)
    end
    local background = s.healthBackgroundPath
    PaintHealthBackground(s, m.classic, background)
    art:ClearAllPoints()
    if m.classic then
        -- The Classic art is centered on the container, not stretched over the fill.
        art:SetSize(128 * m.horizontal, 16 * m.vertical)
        art:SetPoint("CENTER", bar, "CENTER", 8.625 * m.horizontal, -0.5 * m.vertical)
    else
        art:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 3)
        art:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -6)
    end
    local show = editor:LayerOn("health") and not m.namesOnly
    local showNative = m.skinDisabled or not Styled(s.prefix, m.scope) or not Style.HideNativeOutline(bars, s.prefix)
    local nativeVisible = showNative and not OutlineOff(s, m, bars)
    art:SetShown(show and (background or nativeVisible) and true or false)
    local selected = s.selectedBar
    selected:SetAtlas(m.forever and "UI-HUD-CoolDownManager-Selected-yellow" or "UI-HUD-Nameplates-Selected")
    selected:ClearAllPoints()
    selected:SetPoint("TOPLEFT", art, "TOPLEFT", m.forever and -3 or -1, m.forever and 2 or 1)
    selected:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", m.forever and 0 or -3, m.forever and 2 or 3)
    PaintSelection(s, m, selected, show and not m.classic)
end

local function SampleLevel(m, prefix)
    local read = m.forever and UnitEffectiveLevel or UnitLevel
    local value = read and read("player")
    if not P.Suite.Public(value) or type(value) ~= "number" or value < 1 then
        value = m.forever and 60 or 90
    end
    if prefix == "enemy" then
        if m.role == 4 then return "??" end
        if m.role == 9 then return math.max(1, value - 15) end
    end
    return value
end

function Preview.PaintLevel(editor, s, m, setup, place)
    local mode, prefix, level, label = m.levelMode, s.prefix, s.level, s.levelText
    local shown = mode ~= nil and editor:LayerOn("level")
    level._npLevelMode = mode
    level:SetShown(shown)
    if not shown then return end
    local badge, classic, number = mode == "badge", mode == "classic", mode == "number"
    local nativeHeight = (m.style == 0 or m.style == 2) and 23 or 16
    local custom = number and Get(m, prefix .. "LevelSize") or 0
    local size = number and (m.customPlateSize and Style.ScaleFontSize(custom, m.view, m.classic, 10) or custom) or 0
    if size <= 0 then size = setup("levelFontHeight", 10 * m.vertical) end
    local offset = Styled(prefix, m.scope) and "Level"
    local anchor = number and offset and Style.Anchors[Get(m, prefix .. "LevelAnchor")]
    if anchor then
        place(s, level, "CENTER", s.bar, anchor, 0, 0, offset)
    elseif badge and m.forever then
        place(s, level, "LEFT", s.bar, "RIGHT", 5, 0.5, offset)
    elseif classic then
        place(s, level, "CENTER", s.bar, "RIGHT", 10 * m.horizontal, 0, offset)
    else
        place(s, level, "RIGHT", s.bar, "LEFT", -4, 0, offset)
    end
    level:SetSize(badge and setup("playerLevelDiffWidth", (m.forever and 28 or 16) * m.classificationScale)
            or classic and setup("levelIconWidth", 15 * m.horizontal) or math.max(24, size * 2),
        badge and setup("playerLevelDiffHeight", nativeHeight * m.classificationScale)
            or classic and setup("levelIconHeight", 15 * m.vertical) or math.max(16, size))
    s.levelBack:SetShown(badge)
    if badge then s.levelBack:SetAtlas("ui-hud-nameplates-levelindicator") end
    PaintSelection(s, m, s.levelSelected, badge and m.forever, badge and m.forever)
    local sample = SampleLevel(m, prefix)
    local skull = not number and sample == "??"
    s.levelSkull:SetShown(skull)
    if skull then
        if m.forever then
            s.levelSkull:SetAtlas("ui-hud-nameplates-levelindicator-skull")
        else
            s.levelSkull:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
        end
        local height = level:GetHeight()
        s.levelSkull:SetSize(height, height)
    end
    label:SetShown(not skull)
    label:SetText(sample)
    P.Suite.NameplateText.PaintLabel(label, m.view, prefix, size)
    -- An active part shows on every sample: the elite ring too (silver on the rare sample, gold on the others).
    local ring = number and Get(m, prefix .. "LevelElite") and Style.LevelRing(m.role == 3 and "rare" or "elite")
    if ring or s.levelRing then
        s.levelRing = s.levelRing or Style.LevelRingRegions(level)
        Style.PaintLevelRing(s.levelRing, level, ring, level:GetWidth(), sample == "??")
    end
    label:SetJustifyH(number and not anchor and not ring and "RIGHT" or "CENTER")
    local color = P.Suite.NameplateText.Tint(m.view, prefix .. "LevelText") or ring and sample == "??" and Style.LevelRingBossText
        or prefix == "enemy" and (not number or Get(m, "enemyLevelColor"))
        and (m.role == 9 and TRIVIAL_DIFFICULTY_COLOR or FAIR_DIFFICULTY_COLOR) or ring and Style.LevelRingText
    if color then
        label:SetTextColor(color.r, color.g, color.b)
    else
        label:SetTextColor(1, 1, 1)
    end
end

local RAID_POINTS = { [2] = { "RIGHT", "LEFT", -3, 0 }, [3] = { "LEFT", "RIGHT", 3, 0 },
    [4] = { "BOTTOM", "TOP", 0, 3 }, [5] = { "CENTER", "CENTER", 0, 0 } }
function Preview.PlaceRaid(s, m, styled, place)
    local prefix, raid = s.prefix, s.raid
    local choice = styled and Get(m, prefix .. "RaidRelativeAnchor")
    local anchor = RAID_POINTS[choice]
    if anchor then
        place(s, raid, anchor[1], choice == 5 and s.bar or s.name, anchor[2], anchor[3], anchor[4], "RaidIcon")
    elseif m.namesOnly then
        -- Runtime subtracts the name displacement from this native link.
        local x = styled and not m.centerName and Get(m, prefix .. "NameOffsetX") or 0
        local y = styled and Get(m, prefix .. "NameOffsetY") + m.textBaseline or 0
        place(s, raid, "BOTTOM", s.name, "TOP", -x, 10 - y, "RaidIcon")
    else place(s, raid, "RIGHT", s.bar, "LEFT", m.classic and -3.5 * m.horizontal or 0, 0, "RaidIcon") end
end

local function StatusSample(editor, s, item)
    s.statusSamples = s.statusSamples or {}
    local visual = s.statusSamples[item.key]
    if visual then return visual end
    local frame = CreateFrame(s.static and "Frame" or "Button", nil, s.cell)
    local content
    if item.sample then
        content = frame:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlateLevel")
        content:SetText(P.Tr(item.sample))
    else
        content = frame:CreateTexture(nil, "ARTWORK")
        if item.atlas then
            content:SetAtlas(item.atlas)
        else
            content:SetTexture(item.texture)
        end
    end
    content:SetAllPoints(frame)
    frame.previewText = item.sample ~= nil -- a text item resizes by its font (the grips scale it)
    if not s.static then
        local key = s.prefix .. item.key
        editor:Bind(frame, s.prefix .. "." .. item.key, P.Tr(item.label),
            key .. "OffsetX", key .. "OffsetY", s.prefix .. "Markers")
    end
    visual = { frame = PixelLayoutRegion(frame), content = content }
    s.statusSamples[item.key] = visual
    return visual
end

local function PaintIdentity(editor, s, m, player)
    local key = s.prefix .. "IdentityIcon"
    local mode = Get(m, key .. "s") or 1
    if (not editor.showAll and editor.statusSample and editor.statusSample ~= "identity") or not player then
        mode = 1
    end
    if mode == 1 and editor.statusOffsetSample == "identity" and player then mode = 4 end
    if m.namesOnly then mode = X.NameIdentity(mode) end
    if mode == 1 and not s.identitySamples then return end
    local size = Get(m, key .. "Size")
    local x, y = Get(m, key .. "X"), Get(m, key .. "Y")
    local right = Get(m, key .. "Right")
    if mode == 2 or mode >= 4 then x = X.IdentityOffset(s.nameText, right, x) end
    local edge, anchor = right and "LEFT" or "RIGHT", right and "RIGHT" or "LEFT"
    local handle = s.identityHandle
    if mode ~= 1 and not handle and not s.static then
        handle = CreateFrame("Button", nil, s.cell)
        s.identityHandle = handle
        editor:Bind(handle, s.prefix .. ".identity", P.Tr("Player identity icons"), key .. "X", key .. "Y",
            s.prefix .. "Markers")
    end
    if handle then
        handle:SetShown(mode ~= 1)
        handle:ClearAllPoints()
        handle:SetPoint(edge, s.name, anchor, x, y)
        handle:SetSize(mode == 4 and size * 2 + 2 or size, size)
    end
    if not s.identitySamples then
        local owner = handle or s.cell
        s.identitySamples = { PixelLayoutRegion(owner:CreateTexture(nil, "OVERLAY")),
            PixelLayoutRegion(owner:CreateTexture(nil, "OVERLAY")) }
        s.identitySamples[2]:SetAtlas(P.Suite.Client.isForever and "UI-HUD-UnitFrame-SmallCircle-Horde"
            or "UI-HUD-UnitFrame-Player-PVP-HordeIcon")
    end
    local class, faction = s.identitySamples[1], s.identitySamples[2]
    for i, icon in ipairs(s.identitySamples) do
        icon:ClearAllPoints()
        local gap = i == 2 and mode == 4 and size + 2 or 0
        if handle then icon:SetPoint(edge, handle, edge, right and gap or -gap, 0)
        else icon:SetPoint(edge, s.name, anchor, x + (right and gap or -gap), y) end
        icon:SetSize(size, size)
    end
    local showClass = mode == 2 or mode >= 4
    if showClass then
        local art = X.ClassArt("WARRIOR", mode)
        if art then X.PaintClassArt(class, art) else class:SetAtlas("classicon-warrior") end
    end
    class:SetShown(showClass)
    faction:SetShown(mode == 3 or mode == 4)
end

function Preview.PaintPattern(editor, s, m, mouseover, order)
    local view = m.view
    s.hoverPatternOrder = nil
    if not m.skinDisabled and not m.namesOnly and view.look ~= 2 and view[s.prefix] and editor:LayerOn("health") then
        order = order or X.PatternOrder(view)
        for _, signal in ipairs(order) do
            local active = signal == "target" and s.state.target or signal == "focus" and s.state.focus
            local hover = signal == "mouseover"
            if hover and editor:LayerOn("mouseoverPattern")
                or active and editor:LayerOn("highlightBorders") and editor:LayerOn(signal .. "Border") then
                local kind = hover and "hover" or signal
                for _, pattern in ipairs(X.Patterns) do
                    if pattern.kind == kind then
                        local texture, alpha = X.PatternSettings(view, m.scope, pattern, P.Suite.ResolveTexture)
                        -- Only a configured hover above the winning pattern can change the result between paints.
                        if hover and texture then
                            active = mouseover
                            s.hoverPatternOrder, s.patternMouseover = order, active
                        end
                        if active and texture then
                            s.pattern:SetTexture(texture)
                            s.pattern:SetAlpha(alpha / 100 * (m.opacity and m.opacity.health or 1))
                            s.pattern:Show()
                            return
                        end
                    end
                end
            end
        end
    end
    s.pattern:Hide()
end

function Preview.PaintStatus(editor, s, m)
    if m.skinDisabled or not editor:LayerOn("status") or s.prefix ~= editor.sampleKind or not Styled(s.prefix, m.scope) then
        for _, visual in pairs(s.statusSamples or {}) do visual.frame:Hide() end
        for _, icon in ipairs(s.identitySamples or {}) do icon:Hide() end
        if s.identityHandle then s.identityHandle:Hide() end
        return
    end
    local player = s.prefix == "friendly" and not m.friendlyNPC or s.prefix == "enemy" and editor.enemyPlayer == true
    local playerScope = m.scope ~= "neutral" and m.scope ~= "friendlyNpc"
    local forcePlayers = (editor.allStatusSamples or editor.showAll) and playerScope
    PaintIdentity(editor, s, m, editor:LayerOn("identity") and s.name:IsShown()
        and (player or forcePlayers or playerScope and editor.statusSample == "identity"))
    if m.namesOnly and (m.scope ~= "friendly" or not s.name:IsShown() or not (Get(m, "friendlyStatusGroup") or editor.statusOffsetSample == "StatusGroup")) then
        for _, visual in pairs(s.statusSamples or {}) do visual.frame:Hide() end
        return
    end
    for _, item in ipairs(Style.Status) do
        local key = s.prefix .. item.key
        local available = Style.StatusSupported(item, s.prefix)
        local selected = editor.statusSample == item.key
        local placed = available and (not m.namesOnly or item.key == "StatusGroup")
            and (editor.showAll or not editor.statusSample or selected) and editor:LayerOn(item.key)
            and (not item.player or player or forcePlayers or playerScope and selected)
        local visible = placed and (Get(m, key) or editor.statusOffsetSample == item.key)
        if visible then
            local size = Get(m, key .. "Size")
            local visual = StatusSample(editor, s, item)
            local point = Style.StatusAnchor(Get(m, key .. "Anchor")) or "TOP"
            visual.frame:ClearAllPoints()
            visual.frame:SetPoint("CENTER", m.namesOnly and s.name or s.bar, point, Get(m, key .. "OffsetX"), Get(m, key .. "OffsetY"))
            -- The runtime base (Status.lua: the unit frame + layer), as custom aura groups use theirs.
            visual.frame:SetFrameLevel(s.cell:GetFrameLevel() + Get(m, key .. "Layer"))
            local width = size
            if item.sample then
                P.Suite.NameplateText.PaintLabel(visual.content, m.view, s.prefix, size)
                visual.content:SetTextColor(P.RGB(Get(m, key .. "Color")))
                width = math.max(size, visual.content:GetUnboundedStringWidth() + 4)
            end
            visual.frame:SetSize(width, size)
            visual.frame:SetShown(visible and true or false)
        elseif s.statusSamples and s.statusSamples[item.key] then
            s.statusSamples[item.key].frame:Hide()
        end
    end
end

local function NativeScale()
    local value = C_CVar.GetCVar("nameplateSelectedScale")
    if not P.Suite.Public(value) then return 1 end
    return tonumber(value) or 1
end

-- The mouse over a sample's health bar shows what the game shows there
-- (NameplatesPreviewExtras.Hover: the mouseover wash, ring and pattern).
function Preview.Build(_, sample)
    sample.decor = { parent = sample.cell, health = sample.bar, cast = sample.cast }
    P.NameplatesPreviewExtras.Build(sample)
end

local function HeaderPoint(region, ...)
    region:SetPoint(...)
end

local function PaintCastTextures(editor, sample, metrics, style)
    local fillKey = not metrics.skinDisabled and Get(metrics, "nativeCastFillTexture") or ""
    local backKey = not metrics.skinDisabled and Get(metrics, "nativeCastBackgroundTexture") or ""
    local locked = State.Get(editor, "uninterruptible")
    local fill = P.Suite.ResolveTexture(fillKey) or style and style.fill
    local resetFill = not sample.castFillReady or sample.castFillPath ~= fill or sample.castLocked ~= locked
    if resetFill then
        sample.castFillReady = true
        sample.castFillPath, sample.castLocked = fill, locked
        local atlas = locked and "ui-castingbar-uninterruptable" or "ui-castingbar-filling-standard"
        sample.castProgress:SetStatusBarTexture(sample.castFillPath or atlas)
    end
    local r, g, b = 1, 1, 1
    if fill then
        local nr, ng, nb
        r, g, b, nr, ng, nb = Style.CastFillColors(Get(metrics, "nativeCastFillColor"), Get(metrics, "nativeCastLockedColor"))
        if locked then r, g, b = nr, ng, nb end
        if style and State.Get(editor, "interrupted") and style.interruptR then r, g, b = style.interruptR, style.interruptG, style.interruptB end
    end
    if resetFill or sample.castR ~= r or sample.castG ~= g or sample.castB ~= b then
        sample.castR, sample.castG, sample.castB = r, g, b
        sample.castProgress:SetStatusBarColor(r, g, b, 1)
        sample.castProgress:GetStatusBarTexture():SetVertexColor(r, g, b, 1)
    end
    local dark = Get(metrics, "look") == 1 and backKey == "Solid"
    local back = P.Suite.ResolveTexture(backKey) or style and style.background
    local texture = sample.castBack
    local flat = not back and (style or metrics.classicCast) and true or false
    local resetBack = not sample.castBackReady or sample.castBackgroundPath ~= back
        or sample.castBackgroundFlat ~= flat
    if resetBack then
        sample.castBackReady = true
        sample.castBackgroundPath, sample.castBackgroundFlat = back, flat
        if back then
            texture:SetTexture(back)
            texture:ClearTextureSlice()
            texture:SetTexCoord(0, 1, 0, 1)
        elseif not flat then
            texture:SetAtlas("ui-castingbar-background")
        end
    end
    local br, bg, bb, ba = 1, 1, 1, 1
    if style then br, bg, bb, ba = style.backgroundR, style.backgroundG, style.backgroundB, style.backgroundA
    elseif back and not dark then br, bg, bb = .16, .16, .16
    elseif dark or metrics.classicCast then br, bg, bb, ba = 0, 0, 0, .5 end
    if resetBack or sample.castBackR ~= br or sample.castBackG ~= bg or sample.castBackB ~= bb or sample.castBackA ~= ba then
        sample.castBackR, sample.castBackG, sample.castBackB, sample.castBackA = br, bg, bb, ba
        if flat then
            texture:SetVertexColor(1, 1, 1, 1)
            texture:SetColorTexture(br, bg, bb, ba)
        else
            texture:SetVertexColor(br, bg, bb, ba)
        end
    end
end

function Preview.CastPresentation(editor, sample, metrics)
    local style = not metrics.skinDisabled and Style.SharedCastbar(Get(metrics, "look"), metrics.view)
    if sample.castBack then PaintCastTextures(editor, sample, metrics, style) end
    -- The castbar's outline, and the warning edge while the cast targets you.
    P.NameplatesPreviewExtras.CastWarning(editor, sample, metrics, style or nil)
    if sample.castProgress and sample.castProgress.SetReverseFill then
        local reverse = style and style.reverseFill == true or false
        if sample.castReverse ~= reverse then
            sample.castProgress:SetReverseFill(reverse)
            sample.castReverse = reverse
        end
    end
    local side = sample.prefix
    if sample.castText and not Get(metrics, side .. "CastTextColorEnabled") and style and style.textR and style.textG and style.textB
        and (Get(metrics, side .. "CastTextEnabled") ~= false or P.Suite.NameplateText.Shared(metrics.view)) then
        sample.castText:SetTextColor(style.textR, style.textG, style.textB, style.textA)
    end
    local enabled = not metrics.skinDisabled and Get(metrics, "look") ~= 2 and Get(metrics, side)
    sample.castBaseLevel = sample.castBaseLevel or sample.cast:GetFrameLevel()
    local level = sample.castBaseLevel
    if enabled and Get(metrics, side .. "CastForeground") then level = math.max(level, sample.cell:GetFrameLevel() + 10) end
    if level ~= sample.cast:GetFrameLevel() then sample.cast:SetFrameLevel(level) end
    local alpha, mode = 1, Get(metrics, side .. "NameDuringCast")
    if enabled and metrics.showCast and not State.Get(editor, "interrupted") then
        if mode == 2 then alpha = (Get(metrics, side .. "NameCastAlpha") or 35) / 100 end
        if mode == 3 then alpha = 0 end
    end
    sample.castNameOpacity = alpha
    if not metrics.opacity and sample.name:GetAlpha() ~= alpha then sample.name:SetAlpha(alpha) end
    return style
end

function Preview.InterruptedCast(editor, sample, metrics, style)
    local enabled = not metrics.skinDisabled and State.Get(editor, "interrupted") and metrics.showCast
        and Get(metrics, "look") ~= 2 and Get(metrics, "interruptFeedbackEnabled")
    local preview = sample.interruptPreview
    if enabled and not preview then
        local frame = CreateFrame("Frame", nil, sample.cast)
        frame:SetAllPoints(sample.cast)
        frame:SetFrameLevel(sample.castProgress:GetFrameLevel() + 4)
        local fill = frame:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints(frame)
        local text = frame:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlateCastBar")
        text:SetPoint("CENTER", frame, "CENTER")
        preview = { frame = PixelLayoutRegion(frame), fill = fill, text = text }
        sample.interruptPreview = preview
    end
    if not preview then return end
    preview.frame:SetShown(enabled == true)
    if enabled then
        if style and style.interruptR ~= nil and Get(metrics, "interruptFeedbackShared") ~= false then
            preview.fill:SetColorTexture(style.interruptR, style.interruptG, style.interruptB)
        else
            preview.fill:SetColorTexture(P.RGB(Get(metrics, "interruptFeedbackColor")))
        end
        local text = P.Suite.NameplateText
        text.PaintLabel(preview.text, metrics.view, sample.prefix, nil, nil, "SystemFont_NamePlateCastBar")
        preview.text:SetTextColor(P.RGB(Get(metrics, "interruptTextColor")))
        P.SetTranslatedText(preview.text, Get(metrics, "interruptFeedbackWho")
            and P.Tr("Interrupted by %s"):format(text.Sample("friendly")) or P.Tr("Interrupted"))
    end
end

function Preview.CastIcon(sample, place, setupNumber)
    local prefix, m, icon, cast = sample.prefix, sample.metrics, sample.castIcon, sample.cast
    local zoom = m.styled and Get(m, prefix .. "CastIconZoom") or 100
    local combined = m.styled and not m.namesOnly and m.view.castIconCombinedHeight
    local inset = X.CastIconInset(zoom, combined)
    if sample.castIconFill then sample.castIconFill:SetTexCoord(inset, 1 - inset, inset, 1 - inset) end
    local border = m.styled and Get(m, prefix .. "CastIconBorder")
    if border and not sample.castIconBorder then sample.castIconBorder = P.NameplatesEditorTools.PixelBorder(icon) end
    if sample.castIconBorder then
        Style.PaintBorder(sample.castIconBorder, icon, border and Get(m, prefix .. "CastIconBorderSize") or 0,
            Get(m, prefix .. "CastIconBorderColor"))
    end
    local choice = m.styled and Get(m, prefix .. "CastIconRelativeAnchor") or 1
    if combined then
        local size = m.nativeBarHeight + m.heightDelta + m.castHeight + m.castSpacing
        icon:SetSize(size, size)
        X.AnchorCombinedIcon(icon, sample.bar, sample.cast, choice, Get(m, prefix .. "CastIconOffsetX") or 0, Get(m, prefix .. "CastIconOffsetY") or 0)
        return
    end
    icon:SetSize(m.iconWidth, m.iconHeight)
    if choice > 1 then
        local right = choice == 3 or choice == 5
        place(sample, icon, right and "LEFT" or "RIGHT", choice > 3 and sample.bar or cast,
            right and "RIGHT" or "LEFT", right and 3 or -3, 0, "CastIcon")
    elseif m.classicCast then
        local width = 128 * m.horizontal
        local borderWidth = (m.customPlateSize and width or setupNumber("castBarBorderWidth", width)) + m.castWidthDelta
        place(sample, icon, "CENTER", cast, "LEFT", (m.castWidth - borderWidth) / 2 + 2.875 * m.horizontal, -.5 * m.vertical, "CastIcon")
    else
        place(sample, icon, m.castInside and "LEFT" or "TOPLEFT", cast, m.castInside and "LEFT" or "BOTTOMLEFT", 0, 0, "CastIcon")
    end
end

function Preview.CastTimeSize(sample, inherited)
    local m = sample.metrics
    local size = not m.skinDisabled and Styled(sample.prefix, m.scope) and Get(m, sample.prefix .. "CastTimeSize") or 0
    if size == 0 then return inherited end
    size = m.customPlateSize and Style.ScaleFontSize(size, m.view, m.classic, 10) or size
    local text = sample.castTimeText
    local font, _, flags = text:GetFont()
    text:SetFont(font, size, flags)
    return size
end

-- Whether the name and the health value change sides while the name is not centered.
function Preview.HeaderMirrored(s, m)
    return m.styled and s.prefix == "enemy" and Style.MirrorHeader(Get(m, "enemyMirrorHeader"),
        Get(m, "enemyTextMode"), m.nameAnchor, m.namesOnly) and not P.Suite.NameplateText.NameAnchor(m.view, s.prefix)
end

function Preview.PaintMirroredHeader(s, m)
    if m.centerName or not Preview.HeaderMirrored(s, m) then return end
    s.healthText:SetWidth(math.max(1, s.value:GetStringWidth()))
    Style.PlaceMirroredHeader(s.name, s.healthText, s.bar, s.bar, m.nameSpacing,
        Get(m, "enemyNameOffsetX"), Get(m, "enemyNameOffsetY") + m.textBaseline,
        Get(m, "enemyHealthTextOffsetX"), Get(m, "enemyHealthTextOffsetY") + m.textBaseline,
        HeaderPoint)
    s.nameText:SetWidth(math.max(1, s.name:GetWidth()))
    s.nameText:SetJustifyH("RIGHT")
    s.value:SetJustifyH("LEFT")
end

local function PaintPowerText(editor, s, m, power, config)
    local painter = Style.EnemyPower
    local label = painter.PaintText(s.enemyPower, config, P.Suite.GlobalFontPath())
    local textHandle = s.enemyPowerTextHandle
    if label then
        local _, _, format = painter.TextValue(Get(m, "enemyPowerTextMode"))
        label:SetFormattedText(format, power, 100)
        if not textHandle then
            textHandle = CreateFrame("Button", nil, s.enemyPowerHandle)
            s.enemyPowerTextHandle = textHandle
            editor:Bind(textHandle, "enemy.PowerText", "Power Text", "enemyPowerTextOffsetX", "enemyPowerTextOffsetY", "enemyPower")
        end
        textHandle:SetPoint("CENTER", label, "CENTER")
        textHandle:SetSize(math.max(22, label:GetStringWidth()), Get(m, "enemyPowerTextSize") + 4)
    end
    if textHandle then textHandle:SetShown(label ~= nil) end
end

function Preview.Power(editor, s, m)
    if s.prefix ~= "enemy" then return end
    local handle, bar = s.enemyPowerHandle, s.enemyPower
    local config = m.barSettings
    local edit = editor.textSample == "PowerText" or editor.layerContext == "power"
    if m.skinDisabled or m.namesOnly or editor.sampleKind ~= "enemy"
        or not (editor:LayerOn("enemyPower") and (edit or editor:LayerActive("enemyPower"))) then
        if handle then handle:Hide() end
        return
    end
    local painter = Style.EnemyPower
    if edit and config.look ~= 2 and (not config.enemyPowerEnabled or editor.textSample == "PowerText" and not config.enemyPowerTextVisible) then
        config = setmetatable({ enemyPowerEnabled = true, enemyPowerTextVisible = editor.textSample == "PowerText"
            or config.enemyPowerTextVisible }, { __index = config })
    end
    local plan = painter.Plan(config, bar and bar.enemyPowerPlan)
    if not plan.enabled then
        if handle then handle:Hide() end
        return
    end
    if not bar then
        handle = CreateFrame("Button", nil, s.cell)
        bar = painter.Create(handle)
        bar:SetAllPoints(handle)
        PixelLayoutRegion(handle) -- the power StatusBar keeps its fill unrounded.
        bar:SetMinMaxValues(0, 100)
        bar:Show()
        s.enemyPowerHandle, s.enemyPower = handle, bar
        s.enemyPowerBottom = CreateFrame("Frame", nil, s.cell)
        s.enemyPowerBottom:SetSize(1, 1)
        editor:Bind(handle, "enemy.Power", "Enemy power bar", "enemyPowerOffsetX", "enemyPowerOffsetY", "enemyPower")
    end
    -- Follow the native cast container even while its sample is hidden.
    local castContainerHeight = m.castHeight + (m.castInside and 0 or m.iconHeight)
    s.enemyPowerBottom:SetPoint("BOTTOM", s.cell, "CENTER", 0, -4 - m.nativeBarHeight / 2 - m.castSpacing - castContainerHeight)
    handle._npNativeWidth = m.barWidth
    handle:SetHeight(painter.Height(plan))
    painter.Place(handle, s.bar, s.enemyPowerBottom, plan)
    local _, token = painter.Resource(plan.source)
    local resourceColor = plan.byType and PowerBarColor[token or "MANA"]
    if resourceColor then painter.Paint(bar, plan, resourceColor.r, resourceColor.g, resourceColor.b)
    else painter.Paint(bar, plan) end
    local power = editor.enemyPlayer and 38 or 66
    painter.SetValue(bar, power, plan.interpolation)
    painter.PreviewLoss(bar, plan, power)
    PaintPowerText(editor, s, m, power, config)
    handle:Show()
end

local function PaintFocusHandle(editor, sample)
    if sample.static or sample.prefix ~= "enemy" then return end
    local marker = sample.decor.focusMarker
    local visible = marker and marker:IsShown()
    local handle = sample.focusHandle
    if marker and not handle then
        handle = CreateFrame("Button", nil, sample.cell)
        sample.focusHandle = handle
        editor:Bind(handle, "enemy.focusMarker", P.Tr("Focus marker"), "enemyFocusMarkerX", "enemyFocusMarkerY", "enemyMarkers")
        handle:SetAllPoints(marker)
        handle._npGrow = { .5, .5 } -- the art sits at CENTER (critic B2)
    end
    if handle then handle:SetShown(visible == true) end
end

function Preview.Paint(editor, s, m)
    Preview.PaintOpacity(editor, s, m)
    local p = Draw.Plan(m.barSettings, s.prefix)
    if not editor:LayerOn("outerFrame") then p.outer = false end
    if not editor:LayerOn("shadow") then p.shadow = false end
    if not editor:LayerOn("glow") then p.glow = 1 end
    if not editor:LayerOn("threshold") or not editor.showAll and editor.statusSample and editor.statusSample ~= "Threshold" then
        p.threshold = false
    end
    if editor.statusOffsetSample == "focusMarker" then p.focus = true end
    -- "~= false": the composite draws the focus diamond; the glow follows the plate's real focus.
    local focusSample = State.Shown(editor, "focus")
    if p.glow == 4 and not s.state.focus then p.glow = 1 end
    if not editor:LayerOn("focusMarker") or not editor.showAll and editor.statusSample and editor.statusSample ~= "focusMarker" then
        p.focus = false
    elseif editor.statusSample == "focusMarker" or editor.allStatusSamples then
        focusSample = true
    end
    local view = m.view
    local scale = s.state.target and Draw.TargetScale(view, NativeScale()) or 1
    if m.styled and not s.static then
        if s.state.focus and view.focusScaleEnabled then scale = scale * X.ScaleFactor(view.focusScalePercent) end
        if m.showCast and view.castingScaleEnabled and editor.castingSample ~= false and not State.Get(editor, "interrupted") then
            scale = scale * X.ScaleFactor(view.castingScalePercent)
        end
    end
    s.cell:SetScale(scale)
    if m.skinDisabled or m.namesOnly or not editor:LayerOn("health") or Get(m, "look") == 2 or not Get(m, s.prefix) then
        Draw.Hide(s.decor)
        if s.focusHandle then s.focusHandle:Hide() end
        return
    end
    Draw.Paint(s.decor, p, s.state.target, focusSample, m.showCast)
    PaintFocusHandle(editor, s)
end
