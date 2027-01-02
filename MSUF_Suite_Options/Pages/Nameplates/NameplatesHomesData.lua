local _, P = ...
-- Where every nameplate setting lives in the editor (Menu/EditorHomes.lua; the format: HOMES-SEAM): the list rows
-- (homes), their sections and the rules that put each setting of a part in one section. Rules name the registry
-- data's keys (NameplatesRegistryData*.lua); "<home>/<section>" places a setting in another home.
-- + keeps a section visible, ~ is a caption. A fold styled "open" starts expanded.
local Data = {}
P.NameplatesHomesData = Data
-- The three health fills of the picture: the mob type colors, Blizzard's own fill, the MSUF unit frame NPC colors.
local MOB = { { 0.75, 0.2, 0.75 }, { 0.2, 0.6, 0.9 }, { 0.8, 0.2, 0.2 }, { 0.6, 0.45, 0.85 } }
local BLIZZARD = { { 0.8, 0.15, 0.15 }, { 0.85, 0.75, 0.1 } }
local UNIT_FRAMES = { { 0.72, 0.6, 0.5 } }
Data.tiles = {
    ["health/Color"] = {
        { label = "By mob type", colors = MOB, set = { ["*RoleColors"] = true, ["*UnitFrameColors"] = false } },
        { label = "Like Blizzard", colors = BLIZZARD, set = { ["*RoleColors"] = false } },
        { label = "Like unit frames", colors = UNIT_FRAMES, set = { ["*RoleColors"] = true, ["*UnitFrameColors"] = true } },
    },
}
-- These shortcuts share the ordinary display and visibility settings with Whole nameplate.
local function FriendlyPicture(button, _, _, def)
    local name = P.T.Font(button, "GameFontNormal", "", P.T.colors.text)
    name:SetPoint("TOP", button, "TOP", 0, -5)
    P.SetTranslatedText(name, "Jainara")
    if def.set.friendlyNameClassColor ~= 3 then name:SetTextColor(.25, .78, .92, 1) end
    if def.set.friendlyNamesOnly >= 3 then
        local bar = button:CreateTexture(nil, "ARTWORK")
        bar:SetSize(math.min(100, button:GetWidth() - 12), 4)
        bar:SetPoint("TOP", name, "BOTTOM", 0, -1)
        bar:SetColorTexture(.25, .78, .92, 1)
    end
end

local function ChoiceTiles(id, tiles)
    local values = {}
    for i, tile in ipairs(tiles) do values[i] = tile.set end
    return { id = id, editor = "homeTiles", columns = 2, keys = {}, record = {}, tiles = tiles, values = values }
end

local function FriendlyPanel(list, scope, mod)
    if scope ~= "friendly" then return end
    local looks = ChoiceTiles("friendlyLooks", {
        { label = "Just the name", paint = FriendlyPicture, set = { friendlyNamesOnly = 2, friendlyNameClassColor = 2,
            friendlyNameColorEnabled = false } },
        { label = "Quiet name", paint = FriendlyPicture, set = { friendlyNamesOnly = 2, friendlyNameClassColor = 3,
            friendlyNameColorEnabled = false } },
        { label = "Name and bar", paint = FriendlyPicture, set = { friendlyNamesOnly = 4 } },
        { label = "Bars, names in my group", paint = FriendlyPicture, set = { friendlyNamesOnly = 5 } },
    })
    local colors = ChoiceTiles("friendlyColors", {
        { label = "Class color", colors = { { .25, .78, .92 }, { .96, .55, .73 }, { .67, .83, .45 }, { .78, .61, .43 } },
            set = { friendlyNameClassColor = 2, friendlyNameColorEnabled = false } },
        { label = "One color", colors = { { 1, 1, 1 } }, set = { friendlyNameClassColor = 3, friendlyNameColorEnabled = true } },
    })
    local color, extra = list[1]
    local later = {}
    for i = #list, 1, -1 do
        if list[i].id == "Place" or list[i].id == "While casting" then
            table.insert(later, 1, table.remove(list, i))
        end
    end
    if color and color.id == "Color" then
        extra = color.plan
        color.plan = { colors }
    end
    table.insert(list, 1, { id = "Pick a look", title = "Pick a look", style = "title", keys = {}, plan = { looks } })
    local locations = {}
    for _, item in ipairs({ { "World", "Outside" }, { "Dungeon", "In dungeons" }, { "PvP", "In PvP" } }) do
        local key = string.format("friendlyPlayer%sVisible", item[1])
        if mod.rows.Rule(key) then locations[#locations + 1] = { key, item[2] } end
    end
    if #locations > 0 then
        list[#list + 1] = { id = "When shown", title = "When shown", style = "title", keys = {},
            plan = { { id = "friendlyLocations", editor = "friendlyLocations", keys = {}, record = {}, locations = locations } } }
    end
    for _, group in ipairs(later) do list[#list + 1] = group end
    if extra then
        list[#list + 1] = { id = "Name options", title = "Name options", style = "fold", closed = true,
            section = {}, keys = {}, plan = extra }
    end
end

local function HealthPanel(list, scope)
    if scope ~= "enemy" and scope ~= "neutral" then return end
    for _, group in ipairs(list) do
        if group.id == "Color" then
            group.plan[#group.plan + 1] = { id = scope == "enemy" and "aggroLink:enemy" or "aggroLink:neutral",
                editor = "aggroLink", scope = scope, keys = {}, record = {} }
            return
        end
    end
end

-- A custom row belongs to one plate type and follows its saved aura type, including on Undo.
local Display = P.Suite.NameplateAuraDisplay
local CUSTOM, BUFF_PARTS = {}, { "buffs" }
for _, row in ipairs(Display.Containers) do
    if row.kind == "custom" then
        CUSTOM[row.element] = row
        BUFF_PARTS[#BUFF_PARTS + 1] = row.element
    end
end
local function AuraHome(key, scope)
    local row = CUSTOM[key]
    local plate = row and Display.Scope(scope)
    if plate then return P.Get("nameplates", Display.Prefix(plate, row) .. "Type") == 1 and "buffs" or "auras" end
end

-- Cache a different picker for each of the eight possible assignments of the three rows.
local function AuraSignature(scope)
    local mask = 0
    for i = 2, #BUFF_PARTS do mask = 2 * mask + (AuraHome(BUFF_PARTS[i], scope) == "buffs" and 1 or 0) end
    return ":" .. mask
end
local AUX = { auraCountdown = true, auraStacks = true }
local MAIN, EMPTY = { "auras", "auraCountdown", "auraStacks" }, {}
local function AuraParts(home, focus)
    if not focus then return home.key == "buffs" and BUFF_PARTS or home.parts end
    if focus.key == "auras" or AUX[focus.key] then return MAIN end
    return EMPTY
end

-- Both native tabs edit the same Blizzard setting. Keep its one search and reset destination on Debuffs.
local function FilterBlocked()
    local enabled, reason = P.RuleEnabled("nameplates", P.catalog.nameplates.rules.personalAuras, nil, true)
    if not enabled then return reason end
end
local PERSONAL = {
    { label = "Default", set = { personalAuras = 1 }, blocked = FilterBlocked },
    { label = "Show all", set = { personalAuras = 2 }, blocked = FilterBlocked },
    { label = "Filtered", set = { personalAuras = 3 }, blocked = FilterBlocked },
}
local function PersonalFilters(mod, part)
    local spec = ChoiceTiles("personalAuras", PERSONAL)
    spec.heading, spec.columns, spec.keys = "Personal auras", 3, { "personalAuras" }
    spec.record, spec.part = mod.registry.Setting("personalAuras"), part
    spec.registryGroup = spec.record.group
    return { id = "Personal auras", title = "Personal auras", style = "title", editWhileOff = true,
        plan = { spec }, keys = part.key == "auras" and spec.keys or EMPTY }
end

local function AuraSections(groups, scope, mod, focus)
    if not focus then return end
    local part = AUX[focus.key] and mod.registry.Part("auras") or focus
    local keys = mod.registry.PresenceFor(part, scope)
    local label = CUSTOM[part.key] and CUSTOM[part.key].label or part.label
    local id = "show:" .. part.key
    -- Native rows keep their individual NPC/player controls below the joint visibility switch.
    if keys[1] then
        table.insert(groups, 2, { id = id, title = P.Tr("Show %s"):format(P.Tr(label)), style = "title",
            section = {}, headed = true, switchKey = keys[1], keys = mod.registry.SwitchOnly(mod.registry.Setting(keys[1]), keys[1])
                and keys or EMPTY, plan = EMPTY })
    end
    if part.key == "auras" or part.key == "buffs" then
        for index, group in ipairs(groups) do
            if group.id == "Personal auras" then table.remove(groups, index) break end
        end
        table.insert(groups, 3, PersonalFilters(mod, part))
    end
    for _, group in ipairs(groups) do
        if group.id == "Aura countdown" or group.id == "Aura stacks" then
            group.editWhileOff = true
        elseif group.id == "Spells" then
            group.editWhileOff = true
            for index, spec in ipairs(group.plan) do
                if spec.overlay == "spellList" then
                    table.insert(group.plan, 1, table.remove(group.plan, index))
                    break
                end
            end
        end
    end
end

local AURA_SECTIONS = { "+Spells", "+Personal auras", "+Filter by", "+Which ones", "+Which buffs", "+Rows and place", "Icon look",
    "Aura countdown", "Aura stacks", "Countdown and stacks", "Duration bar", "Mouse", "Every aura row" }
Data.homes = {
    { key = "plate", label = "Whole nameplate", sub = "Size, distance, when shown", switch = "plate",
        parts = { "plate", "visibility", "opacity" },
        styles = { Size = "open", Look = "open" },
        sections = { "Size", "Look", "~When it shows", "Which plates show", "Stacking and distance", "Click area and range",
            "Personal resource display", "~How it looks", "Opacity", "Font", "Long names", "Other text", "Guild and title" } },
    { key = "health", label = "Health bar", arrange = HealthPanel, sub = "Mob colors, absorbs, shape", switch = "health",
        parts = { "health", "threshold" },
        sections = { "+Color", "~Changes its color when", "It is casting", "My DoTs are on it", "It can be executed",
            "~How it looks", "Texture", "Absorbs", "Shape", "Gradient and gloss", "~Colors by mob", "Which mob types",
            "Other colors", "Quest mobs" },
        switches = { ["It is casting"] = "*CastHealthColors", ["My DoTs are on it"] = "*AuraColorsEnabled",
            ["It can be executed"] = "*ThresholdEnabled", ["Quest mobs"] = "*QuestColors",
            ["Gradient and gloss"] = "*HealthGradientEnabled" },
        styles = { ["Color"] = "tiles" } },
    { key = "power", label = "Power bar", switch = "enemyPower", parts = { "enemyPower" },
        sections = { "+Where it sits", "+Color", "~How it looks", "Texture and fill", "Border", "Gradient and gloss" },
        switches = { ["Gradient and gloss"] = "*PowerGradientEnabled" } },
    -- Its own row under the Power bar (owner 2026-12-19): the list switch, and in the column the same switch on
    -- its section's heading; width, height and Y stay with its handle in the preview.
    { key = "classResource", label = "Class resource", listSwitch = "classResource", parts = { "classResource" },
        sections = { "Class resource" }, styles = { ["Class resource"] = "open" },
        switches = { ["Class resource"] = "*TargetClassResource" } },
    { key = "threat", label = "Threat", switch = "aggroBorder", sub = "Tank colors, border, flash",
        parts = { "aggroBorder", "threatFlash", "threatHighlight", "ExtraTextThreat", "ExtraTextTankThreat" },
        sections = { "+Health bar", "Tank colors", "Aggro border", "Aggro flash", "Aggro highlight", "Threat percentage", "Threat to the tank" },
        switches = { ["Aggro flash"] = "threatFlash" } },
    { key = "name", label = "Name", arrange = FriendlyPanel, titles = { friendly = "Friendly players" }, sub = "Level, guild, NPC title", switch = "name",
        parts = { "name", "identity", "StatusGroup", "level", "ExtraTextGuild", "ExtraTextTitle" },
        sections = { "+Color", "~With the name", "Class icon", "Raid group", "PvP and group markers", "Place", "Realm", "Hide realm names", "Long names", "Font and outline", "Only on mouseover",
            "While casting", "~Next to the name", "Level", "Guild name", "NPC title" },
        switches = { ["Class icon"] = "*IdentityIcons", ["Raid group"] = "friendlyStatusGroup",
            ["Hide realm names"] = "enemyHideRealm", ["Only on mouseover"] = "*NameMouseover", ["Level"] = "*LevelEnabled", ["Guild name"] = "*ExtraTextGuild",
            ["NPC title"] = "*ExtraTextTitle" } },
    { key = "healthText", label = "Health text", sub = "Percent, value, absorb", switch = "healthText",
        parts = { "healthText", "ExtraTextAbsorb" },
        sections = { "+What it shows", "Font and outline", "Only on mouseover", "Absorb amount" },
        switches = { ["Only on mouseover"] = "*HealthTextMouseover", ["Absorb amount"] = "*ExtraTextAbsorb" } },
    { key = "powerText", label = "Power text", switch = "powerText", lockSections = true, parts = { "powerText", "ExtraTextResource" },
        sections = { "+What it shows", "Only on mouseover", "Current and maximum text" },
        switches = { ["Only on mouseover"] = "*PowerTextMouseover", ["Current and maximum text"] = "*ExtraTextResource" } },
    { key = "forces", label = "Mythic+ enemy forces", switch = "ExtraTextForces", parts = { "ExtraTextForces" },
        sections = { "+What it shows", "+Place", "+Color" } },
    { key = "questProgress", label = "Quest objective progress", switch = "ExtraTextQuest", parts = { "ExtraTextQuest" },
        sections = { "+What it shows", "+Place", "+Color" } },
    { key = "cast", label = "Castbar", sub = "All plates", switch = "cast", headerColors = "Color",
        styles = { ["Cast markers"] = "open" },
        parts = { "cast", "castText", "castTime", "castIcon", "castTarget", "castShield" },
        sections = { "+What it shows", "+Color", "Border", "Cast markers", "Look", "~Changes when", "Interrupted", "It targets you", "~Its parts",
            "Spell name", "Cast time", "Spell icon" },
        switches = { ["Interrupted"] = "*InterruptFeedbackEnabled", ["Cast time"] = "*CastTimeEnabled" } },
    { key = "auras", label = "Debuffs", sub = "My DoTs, control, own rows", picker = true,
        parts = { "auras", "controlAura", "Tracked", "CustomOne", "CustomTwo", "CustomThree", "auraCountdown", "auraStacks" },
        auraTabs = true, auxiliary = AUX, resolve = AuraHome, signature = AuraSignature, partsFor = AuraParts,
        sections = AURA_SECTIONS, arrange = AuraSections,
        switches = { ["Aura countdown"] = "*AuraTimeText", ["Aura stacks"] = "*AuraStackText" } },
    { key = "buffs", label = "Buffs", picker = true, parts = { "buffs" },
        auraTabs = true, resolve = AuraHome, signature = AuraSignature, partsFor = AuraParts,
        sections = AURA_SECTIONS, arrange = AuraSections },
    { key = "targetArrows", label = "Target arrows", listSwitch = "target", parts = { "target" },
        sections = { "Target arrows" }, styles = { ["Target arrows"] = "open" }, switches = { ["Target arrows"] = "*TargetMarker" } },
    { key = "focusMarker", label = "Focus marker", listSwitch = "focusMarker", parts = { "focusMarker" },
        sections = { "Focus marker" }, styles = { ["Focus marker"] = "open" }, switches = { ["Focus marker"] = "*FocusMarker" } },
    { key = "mouseover", label = "Mouseover",
        parts = { "mouseoverBorder", "mouseoverTexture", "mouseoverGlow", "mouseoverPattern", "mouseoverExtras", "mouseoverMarker" },
        sections = { "+Mouseover border", "+Mouseover texture", "Mouseover glow", "Pattern", "Brighten the health bar under the mouse",
            "Mouseover marker" },
        switches = { ["Mouseover border"] = "*HighlightMouseover", ["Mouseover texture"] = "*MouseoverTextureEnabled",
            ["Mouseover glow"] = "*MouseoverGlow", Pattern = "*HoverPatternEnabled", ["Mouseover marker"] = "*MouseoverMarkerEnabled",
            ["Brighten the health bar under the mouse"] = "*MouseoverHighlight" } },
    { key = "targetFocus", label = "Target and focus",
        parts = { "targetBorder", "focusBorder", "highlightBorders", "targetScale", "softTarget" },
        sections = { "+Target border", "Focus border", "Border thickness and order", "Bigger plates", "Dim the others", "Soft target icon" },
        switches = { ["Target border"] = "*HighlightTarget", ["Focus border"] = "*HighlightFocus",
            ["Bigger plates"] = "targetScaleEnabled", ["Dim the others"] = "*SelectionDim" } },
    { key = "icons", label = "Icons and texts", sub = "Raid marker, elite, quest, dead, AFK", picker = true,
        parts = { "raidIcon", "classification", "eliteMarker", "questMarker", "StatusLeader", "StatusAssist", "StatusRace",
            "StatusClass", "StatusDead", "StatusGhost", "StatusAFK", "StatusAFKTimer", "StatusDND",
            "StatusCombat", "StatusRez", "StatusPvP", "StatusBossNumber", "ExtraTextTarget" },
        sections = { "+Place", "+Color", "+What it shows" } },
    { key = "frame", label = "Border and shadow", switch = "border", sub = "Backdrop, outer frame, glow",
        parts = { "border", "backdrop", "outerFrame", "shadow", "glow" },
        sections = { "+Border", "Backdrop", "Outer frame", "Shadow", "Glow" },
        switches = { ["Backdrop"] = "*BackdropEnabled", ["Outer frame"] = "*OuterFrame", ["Shadow"] = "*ShadowEnabled",
            ["Glow"] = "*GlowEnabled" } },
}
-- Each home's symbol in the parts list (EditorHomesList): a key of MSUF 8.0's part symbols, or one of the page's own.
Data.symbols = { plate = "Whole frame", health = "Health bar", power = "Power bar", classResource = "Class resource",
    threat = "nameplates.threat", name = "Name", forces = "Health text", questProgress = "Status icons",
    healthText = "Health text", powerText = "Power text", cast = "Castbar", auras = "Debuffs", buffs = "Buffs",
    targetArrows = "Member targets", focusMarker = "Status icons", mouseover = "Border and shape",
    targetFocus = "Member targets", icons = "Status icons", frame = "Border and shape" }
-- Threat: a red "!" of two plain pieces (PartSymbols' piece format).
local RED = { .85, .27, .27 }
Data.ownSymbols = { ["nameplates.threat"] = { { false, 3, 8, 0, 2, RED }, { false, 3, 3, 0, -5, RED } } }
local rules = {}
Data.rules = rules
rules.plate = {
    ["Size"] = "*BarGeometry *PlateSize",
    ["Look"] = "*Look uiShape nativeStyle *PlateNameOnly neutralNameOnlyMode friendlyNamesOnly friendlyNPCs *SkinEnabled",
    ["targetFocus/Dim the others"] = "*SelectionDim *SelectionDimPercent",
    ["Guild and title"] = "playerGuildNames playerTitles",
    ["Font"] = "nameplates.fontOverride nameplates.fontKey nameplates.noOutline nameplates.boldText nameplates.fontColorR nameplates.fontColorG"
        .. " nameplates.fontColorB nameplates.fontMonochrome nameplates.fontSlug nameplates.textBackdrop nameplates.fontShadowOpacity"
        .. " nameplates.fontShadowDistance nameplates.fontShadowStrength nameplates.fontTextAlpha nameplates.fontBaselineOffset",
    ["Other text"] = "*LabelTextEnabled *LabelTextOutline *LabelTextRendering *LabelTextShadow *LabelTextShadowOpacity *LabelTextShadowDistance",
    ["Stacking and distance"] = "nativeSize plateStackEnemy plateStackFriendly plateMaxDistanceMode plateMaxDistance plateOccludedMode plateOccludedPercent"
        .. " plateFadeDistance plateShrinkDistance plateSpacingMode plateOverlapV plateOverlapH plateMotionSpeed plateInsetMode plateTopInset"
        .. " plateBottomInset plateClampTarget",
    ["Personal resource display"] = "nameplatePersonalEnabled nameplatePersonalStyle nameplatePersonalTexture"
        .. " nameplatePersonalAuras nameplatePersonalAuraCount"
        .. " nameplatePersonalAuraSize",
    ["Click area and range"] = "*ClickboxEnabled *ClickboxWidth *ClickboxHeight *RangeEnabled *RangeSpell *RangeAlpha *RangeUnknownAlpha *RangeText"
        .. " *RangeTextColor *PlateClickThrough *RangeAuto",
}
rules.health = {
    ["Texture"] = "*BarsOverride *HealthChange *NativeHealthFillTexture *NativeFocusHealthFillTexture *NativeHealthBackgroundTexture",
    ["Color"] = "*BaseFillEnabled *BaseFillColor classColors *RoleColors *UnitFrameColors *BossColor *MinibossColor *CasterColor"
        .. " *MeleeColor *TrivialColor *QuestColor colors.npc.color.friendly *HealthColorPriority *HealthColorOrder",
    ["Other colors"] = "*TappedColor *FocusColor *NeutralColor",
    ["Which mob types"] = "*ColorsInDungeons *ColorsOutside *MeleeEnabled *CasterEnabled *MinibossEnabled *BossEnabled *QuestEnabled *TappedEnabled"
        .. " *FocusEnabled *NeutralEnabled *TrivialEnabled",
    ["Quest mobs"] = "*QuestColors *QuestReactionColors *QuestNeutralColor *QuestHostileColor",
    ["threat/Health bar"] = "*AggroFillEnabled *AggroFillColor *AggroPulse",
    ["threat/Tank colors"] = "*TankMode *ThreatLostEnabled *ThreatWarningEnabled *OtherTankEnabled *ThreatLostColor *ThreatWarningColor"
        .. " *TankModeColor *OtherTankColor *ThreatTransitionEnabled *ThreatTransitionColor",
    ["It is casting"] = "*CastHealthColors *CastHealthInterruptible *CastHealthLocked",
    ["My DoTs are on it"] = "*AuraColorsEnabled *AuraColorsAll *AuraColorsNoneEnabled *AuraColorsNone *AuraColorsIndividual *AuraColorsData",
    ["Gradient and gloss"] = "*HealthGradientEnabled *HealthGradientStrength *HealthGradientColor *HealthGradientDirLeft *HealthGradientDirRight"
        .. " *HealthGradientDirUp *HealthGradientDirDown *HealthGlossEnabled *HealthGlossStrength",
    ["Shape"] = "*SlantedHealth *SlantedDirection *RoundedHealth",
    ["Absorbs"] = "*NameplateAbsorbMode *NameplateHealAbsorbMode *NameplateHideIncomingHeals",
}
rules.name = {
    ["Place"] = "*NameRelativeAnchor *CenterName *NameVisible",
    ["Color"] = "friendlyNameClassColor *NameColorEnabled *NameColor enemyPlateNameClassColor enemyPlateNameTypeColor *PlateNameTypeColor"
        .. " *ThreatNameColor nameplates.nameColorMode nameplates.nameClassColor nameplates.npcNameRed nameplates.nameNpcClassColor"
        .. " nameplates.nameColorR nameplates.nameColorG nameplates.nameColorB",
    ["Font and outline"] = "*NameStyleOverride *TextEnabled *CustomFont *NameFont *TextOutline *TextRendering *TextShadow *TextShadowOpacity *TextShadowDistance",
    ["Realm"] = "friendlyRealm",
    ["Hide realm names"] = "enemyHideRealm",
    ["Only on mouseover"] = "*NameMouseover *NameFadeIn *NameFadeOut",
    ["Long names"] = "*NameShorteningOverride *NameFormattingEnabled *NameTextUseCustomSettings *NameFormat *NameMaxChars *NameClipSide *NameNoEllipsis",
    ["plate/Long names"] = "nameplates.nameFormat nameplates.shortenNameMaxChars nameplates.shortenNames",
    ["While casting"] = "*NameDuringCast *NameCastAlpha",
}
rules.healthText = {
    ["What it shows"] = "*MirrorHeader enemyTextMode *HealthTextVisible *HealthTextColorEnabled *HealthTextColor",
    ["Font and outline"] = "*HealthTextStyleOverride *HealthTextFont *HealthTextOutline *HealthTextRendering"
        .. " *HealthTextShadow *HealthTextShadowOpacity *HealthTextShadowDistance",
    ["Only on mouseover"] = "*HealthTextMouseover *HealthTextFadeIn *HealthTextFadeOut",
}
rules.level = {
    ["Level"] = "*LevelAnchor *LevelAppearance *LevelColor *LevelTextColorEnabled *LevelTextColor *LevelElite *LevelEnabled *NameplateHideMaxLevel",
}
rules.cast = {
    ["Border"] = "*CastOutlineSize *CastOutlineColor",
    ["Look"] = "*CastWidthMode *CastForeground *NativeCastFillTexture *NativeCastBackgroundTexture *CastSeamLine",
    ["It targets you"] = "*CastTargetHighlightStyle enemyCastTargetHighlight",
    ["Cast markers"] = "enemyCastImportantMarker enemyCastImportantMarkerColor enemyCastImportantMarkerSize enemyCastImportantMarkerPosition"
        .. " enemyCastOnYouMarker enemyCastOnYouMarkerColor enemyCastOnYouMarkerSize enemyCastOnYouMarkerPosition",
    ["What it shows"] = "enemyCastImportant enemyCastDisplay",
    ["Color"] = "*NativeCastFillColor *NativeCastLockedColor",
    ["Interrupted"] = "*InterruptFeedbackEnabled *InterruptFeedbackShared *InterruptFeedbackDuration *InterruptFeedbackColor"
        .. " *InterruptTextColor *InterruptFeedbackFlash *InterruptFeedbackWho general.kickReadyShowNameplates",
}
rules.castText = {
    ["Spell name"] = "*CastStyleOverride *CastTextEnabled *CastCustomFont *CastFont *CastOutline *CastTextRendering"
        .. " *CastTextShadow *CastTextShadowOpacity *CastTextShadowDistance *CastTextColorEnabled *CastTextColor enemyCastSpellName",
}
rules.castTime = {
    ["Cast time"] = "*CastTimeFormat *CastTimeEnabled *CastTimeColorEnabled *CastTimeColor",
}
rules.castIcon = {
    ["Spell icon"] = "*CastIconRelativeAnchor *CastIconCombinedHeight *CastIconZoom *CastIconBorder *CastIconBorderSize *CastIconBorderColor"
        .. " enemyCastSpellIcon",
}
rules.castTarget = {
    ["What it shows"] = "enemyCastSpellTarget *CastTargetColorEnabled *CastTargetColor",
}
rules.castShield = {
}
rules.enemyPower = {
    ["Where it sits"] = "*PowerEmbed *PowerDetached *PowerSource *PowerEnabled",
    ["Texture and fill"] = "*PowerSmooth *PowerChunked *PowerBackgroundAlpha *PowerFillTexture *PowerBackgroundTexture",
    ["Border"] = "*PowerBorder *PowerBorderSize *PowerBorderColor",
    ["Color"] = "*PowerLossColor *PowerByType *PowerColor *PowerBackgroundColor",
    ["Gradient and gloss"] = "*PowerGradientEnabled *PowerGradientStrength *PowerGradientColor *PowerGradientDirLeft *PowerGradientDirRight"
        .. " *PowerGradientDirUp *PowerGradientDirDown *PowerGlossEnabled *PowerGlossStrength",
}
rules.powerText = {
    ["What it shows"] = "*PowerTextColor *PowerTextVisible *PowerTextMode *PowerTextAnchor *PowerTextOutline *PowerTextRendering"
        .. " *PowerTextShadow *PowerTextShadowOpacity *PowerTextShadowDistance",
    ["Only on mouseover"] = "*PowerTextMouseover *PowerTextFadeIn *PowerTextFadeOut",
}
rules.auras = {
    ["Rows and place"] = "aura*DebuffAnchor aura*DebuffGrowth aura*DebuffPerRow aura*DebuffGap auraScaleMode auraScalePercent auraDebuffPadding",
    ["Icon look"] = "aura*DebuffAlpha",
    ["Personal auras"] = "personalAuras",
    ["Which ones"] = "*AuraMode enemyNpcDebuffs enemyPlayerDebuffs friendlyPlayerDebuffs friendlyNpcDebuffs",
    ["Mouse"] = "*AuraClickthrough aura*DebuffClickthrough",
}
rules.buffs = {
    ["Rows and place"] = "aura*BuffAnchor aura*BuffGrowth aura*BuffPerRow aura*BuffGap",
    ["Icon look"] = "aura*BuffAlpha",
    ["Which buffs"] = "enemyNpcBuffs enemyPlayerBuffs friendlyPlayerBuffs",
    ["Mouse"] = "aura*BuffClickthrough",
}
rules.controlAura = {
    ["Rows and place"] = "aura*ControlAnchor aura*ControlGrowth aura*ControlPerRow aura*ControlGap",
    ["Icon look"] = "aura*ControlAlpha",
    ["Which ones"] = "enemyNpcControl enemyPlayerControl friendlyPlayerControl",
    ["Mouse"] = "aura*ControlClickthrough",
}
rules.CustomOne = {
    ["Rows and place"] = "aura*Custom1Anchor aura*Custom1Growth aura*Custom1Max aura*Custom1PerRow aura*Custom1Gap aura*Custom1Padding",
    ["Icon look"] = "aura*Custom1IconSkin aura*Custom1Pandemic aura*Custom1Zoom aura*Custom1Alpha aura*Custom1Dispel aura*Custom1Swipe"
        .. " aura*Custom1SwipeDirection",
    ["Duration bar"] = "aura*Custom1DurationBarColor aura*Custom1DurationBar aura*Custom1DurationBarDisplay aura*Custom1DurationBarPosition"
        .. " aura*Custom1DurationBarDirection",
    ["Countdown and stacks"] = "aura*Custom1StackText aura*Custom1StackPoint aura*Custom1TimeText aura*Custom1TimeDecimals aura*Custom1TimePoint",
    ["Spells"] = "aura*Custom1SpellsRetail aura*Custom1SpellsForever aura*Custom1Type",
    ["Which ones"] = "aura*Custom1Visible aura*Custom1Missing aura*Custom1MissingAlpha aura*Custom1Name aura*Custom1Display"
        .. " aura*Custom1HideDuplicates aura*Custom1Sort aura*Custom1Order",
    ["Filter by"] = "aura*Custom1OnlyMine aura*Custom1HidePermanent aura*Custom1MaxDuration",
    ["Mouse"] = "aura*Custom1Tooltip aura*Custom1Clickthrough",
    ["Every aura row"] = "*AuraFont *AuraTextOutline *AuraTextRendering *AuraTextShadow *AuraTextShadowOpacity *AuraTextShadowDistance"
        .. " *AuraSwipe *AuraSwipeAlpha *AuraDispelHighlight *AuraEnrageHighlight *AuraPandemicHighlight"
        .. " *AuraPandemicColor *AuraHighlightSize *AuraLargeSpellsRetail *AuraLargeSpellsForever *AuraGlowSpellsRetail *AuraGlowSpellsForever"
        .. " *AuraPandemicSpellsRetail *AuraPandemicSpellsForever",
}
rules.CustomTwo = {
    ["Rows and place"] = "aura*Custom2Anchor aura*Custom2Growth aura*Custom2Max aura*Custom2PerRow aura*Custom2Gap aura*Custom2Padding",
    ["Icon look"] = "aura*Custom2IconSkin aura*Custom2Pandemic aura*Custom2Zoom aura*Custom2Alpha aura*Custom2Dispel aura*Custom2Swipe"
        .. " aura*Custom2SwipeDirection",
    ["Duration bar"] = "aura*Custom2DurationBarColor aura*Custom2DurationBar aura*Custom2DurationBarDisplay aura*Custom2DurationBarPosition"
        .. " aura*Custom2DurationBarDirection",
    ["Countdown and stacks"] = "aura*Custom2StackText aura*Custom2StackPoint aura*Custom2TimeText aura*Custom2TimeDecimals aura*Custom2TimePoint",
    ["Spells"] = "aura*Custom2SpellsRetail aura*Custom2SpellsForever aura*Custom2Type",
    ["Which ones"] = "aura*Custom2Visible aura*Custom2Missing aura*Custom2MissingAlpha aura*Custom2Name aura*Custom2Display"
        .. " aura*Custom2HideDuplicates aura*Custom2Sort aura*Custom2Order",
    ["Filter by"] = "aura*Custom2OnlyMine aura*Custom2HidePermanent aura*Custom2MaxDuration",
    ["Mouse"] = "aura*Custom2Tooltip aura*Custom2Clickthrough",
}
rules.CustomThree = {
    ["Rows and place"] = "aura*Custom3Anchor aura*Custom3Growth aura*Custom3Max aura*Custom3PerRow aura*Custom3Gap aura*Custom3Padding",
    ["Icon look"] = "aura*Custom3IconSkin aura*Custom3Pandemic aura*Custom3Zoom aura*Custom3Alpha aura*Custom3Dispel aura*Custom3Swipe"
        .. " aura*Custom3SwipeDirection",
    ["Duration bar"] = "aura*Custom3DurationBarColor aura*Custom3DurationBar aura*Custom3DurationBarDisplay aura*Custom3DurationBarPosition"
        .. " aura*Custom3DurationBarDirection",
    ["Countdown and stacks"] = "aura*Custom3StackText aura*Custom3StackPoint aura*Custom3TimeText aura*Custom3TimeDecimals aura*Custom3TimePoint",
    ["Spells"] = "aura*Custom3SpellsRetail aura*Custom3SpellsForever aura*Custom3Type",
    ["Which ones"] = "aura*Custom3Visible aura*Custom3Missing aura*Custom3MissingAlpha aura*Custom3Name aura*Custom3Display"
        .. " aura*Custom3HideDuplicates aura*Custom3Sort aura*Custom3Order",
    ["Filter by"] = "aura*Custom3OnlyMine aura*Custom3HidePermanent aura*Custom3MaxDuration",
    ["Mouse"] = "aura*Custom3Tooltip aura*Custom3Clickthrough",
}
rules.Tracked = {
    ["Rows and place"] = "aura*DotsAnchor aura*DotsGrowth aura*DotsMax aura*DotsPerRow aura*DotsGap aura*DotsPadding",
    ["Icon look"] = "aura*DotsIconSkin aura*DotsPandemic aura*DotsZoom aura*DotsAlpha aura*DotsDispel aura*DotsSwipe aura*DotsSwipeDirection",
    ["Duration bar"] = "aura*DotsDurationBarColor aura*DotsDurationBar aura*DotsDurationBarDisplay aura*DotsDurationBarPosition"
        .. " aura*DotsDurationBarDirection",
    ["Countdown and stacks"] = "aura*DotsStackText aura*DotsStackPoint aura*DotsTimeText aura*DotsTimeDecimals aura*DotsTimePoint",
    ["Spells"] = "aura*DotsIDsRetail aura*DotsIDsForever aura*DotsSource aura*DotsType",
    ["Which ones"] = "aura*DotsVisible aura*DotsMissing aura*DotsMissingAlpha aura*DotsDisplay"
        .. " aura*DotsHideDuplicates aura*DotsSort aura*DotsOrder *AuraSunder",
    ["Filter by"] = "aura*DotsOnlyMine aura*DotsHidePermanent aura*DotsMaxDuration",
    ["Mouse"] = "aura*DotsTooltip aura*DotsClickthrough",
}
rules.auraCountdown = {
    ["Aura countdown"] = "*AuraTimePoint *AuraTimeColor *AuraTimeText",
}
rules.auraStacks = {
    ["Aura stacks"] = "*AuraStackPoint *AuraStackColor *AuraStackText",
}
rules.raidIcon = {
    ["Place"] = "*RaidRelativeAnchor",
    ["What it shows"] = "*RaidIcon",
}
rules.classification = {
    ["What it shows"] = "enemyRarityIcon",
}
rules.eliteMarker = {
    ["Place"] = "*EliteMarkerAnchor",
    ["What it shows"] = "*EliteMarker",
}
rules.questMarker = {
    ["Place"] = "*QuestMarkerAnchor",
    ["What it shows"] = "*QuestMarker",
}
rules.target = {
    ["Target arrows"] = "*TargetAnchor *TargetStyle *TargetLayout *TargetDirection *TargetColor *TargetMarker *TargetLockPulse *TargetHideFriendly"
        .. " *TargetMarkerSize *TargetLockRatio *TargetHeight *TargetGap *TargetOutline *TargetOutlineColor *TargetOpacity",
}
rules.classResource = {
    ["Class resource"] = "*TargetClassResource *TargetClassResourceWidth *TargetClassResourceHeight",
}
rules.focusMarker = {
    ["Focus marker"] = "*FocusMarkerStyle *FocusMarkerSize *FocusMarkerDirection *FocusMarkerColor *FocusMarker focusReminderEnabled focusReminderColor",
}
rules.threshold = {
    ["It can be executed"] = "*ThresholdWidth *ThresholdColor *ThresholdEnabled *ExecutePulseEnabled *ExecutePulsePercent *ExecutePulseAlpha"
        .. " *ExecutePulseColor",
}
rules.softTarget = {
    ["Soft target icon"] = "softTargetEnemy softTargetFriend softTargetInteract softTargetIconGate",
}
rules.StatusLeader = {
    ["Place"] = "friendlyStatusLeaderAnchor",
    ["What it shows"] = "friendlyStatusLeader",
}
rules.StatusAssist = {
    ["Place"] = "friendlyStatusAssistAnchor",
    ["What it shows"] = "friendlyStatusAssist",
}
rules.StatusRace = {
    ["Place"] = "*StatusRaceAnchor",
    ["Color"] = "*StatusRaceColor",
    ["What it shows"] = "*StatusRace",
}
rules.StatusClass = {
    ["Place"] = "*StatusClassAnchor",
    ["Color"] = "*StatusClassColor",
    ["What it shows"] = "*StatusClass",
}
rules.StatusGroup = {
    ["Raid group"] = "friendlyStatusGroup friendlyStatusGroupAnchor friendlyStatusGroupColor",
}
rules.StatusDead = {
    ["Place"] = "*StatusDeadAnchor",
    ["Color"] = "*StatusDeadColor",
    ["What it shows"] = "*StatusDead",
}
rules.StatusGhost = {
    ["Place"] = "*StatusGhostAnchor",
    ["Color"] = "*StatusGhostColor",
    ["What it shows"] = "*StatusGhost",
}
rules.StatusAFK = {
    ["Place"] = "*StatusAFKAnchor",
    ["Color"] = "*StatusAFKColor",
    ["What it shows"] = "*StatusAFK",
}
rules.StatusAFKTimer = {
    ["Place"] = "*StatusAFKTimerAnchor",
    ["Color"] = "*StatusAFKTimerColor",
    ["What it shows"] = "*StatusAFKTimer",
}
rules.StatusDND = {
    ["Place"] = "*StatusDNDAnchor",
    ["Color"] = "*StatusDNDColor",
    ["What it shows"] = "*StatusDND",
}
rules.StatusCombat = {
    ["Place"] = "*StatusCombatAnchor",
    ["What it shows"] = "*StatusCombat",
}
rules.StatusRez = {
    ["Place"] = "*StatusRezAnchor",
    ["What it shows"] = "*StatusRez",
}
rules.StatusPvP = {
    ["Place"] = "*StatusPvPAnchor",
    ["What it shows"] = "*StatusPvP",
}
rules.StatusBossNumber = {
    ["Place"] = "*StatusBossNumberAnchor",
    ["Color"] = "*StatusBossNumberColor",
    ["What it shows"] = "*StatusBossNumber",
}
rules.identity = {
    ["Class icon"] = "*IdentityIcons *IdentityIconRight",
    ["PvP and group markers"] = "nameplateArenaNumbers nameplateArenaSpecs nameplateGroupPointer *NameplateObjectives",
}
rules.ExtraTextTarget = {
    ["Place"] = "*ExtraTextTargetAnchor",
    ["Color"] = "*ExtraTextTargetColor",
    ["What it shows"] = "*ExtraTextTargetUnknown *ExtraTextTarget",
}
rules.ExtraTextQuest = {
    ["Place"] = "*ExtraTextQuestAnchor",
    ["Color"] = "*ExtraTextQuestColor",
    ["What it shows"] = "*ExtraTextQuestFormat *ExtraTextQuestUnknown *ExtraTextQuest friendlyExtraTextQuest",
}
rules.ExtraTextGuild = {
    ["Guild name"] = "*ExtraTextGuildAnchor *ExtraTextGuildColor *ExtraTextGuildUnknown *ExtraTextGuild",
}
rules.ExtraTextTitle = {
    ["NPC title"] = "*ExtraTextTitleAnchor *ExtraTextTitleColor *ExtraTextTitleUnknown *ExtraTextTitle",
}
rules.ExtraTextThreat = {
    ["Threat percentage"] = "*ExtraTextThreatAnchor *ExtraTextThreatColor *ExtraTextThreatUnknown enemyExtraTextThreat neutralExtraTextThreat",
}
rules.ExtraTextTankThreat = {
    ["Threat to the tank"] = "*ExtraTextTankThreatAnchor *ExtraTextTankThreatColor *ExtraTextTankThreatUnknown enemyExtraTextTankThreat"
        .. " neutralExtraTextTankThreat",
}
rules.ExtraTextResource = {
    ["Current and maximum text"] = "*ExtraTextResourceAnchor *ExtraTextResourceColor *ExtraTextResourceUnknown *ExtraTextResource",
}
rules.ExtraTextAbsorb = {
    ["Absorb amount"] = "*ExtraTextAbsorbAnchor *ExtraTextAbsorbColor *ExtraTextAbsorbUnknown *ExtraTextAbsorb",
}
rules.ExtraTextForces = {
    ["Place"] = "enemyExtraTextForcesAnchor",
    ["Color"] = "enemyExtraTextForcesColor",
    ["What it shows"] = "enemyExtraTextForcesFormat enemyExtraTextForcesUnknown enemyExtraTextForces",
}
rules.backdrop = {
    ["Backdrop"] = "*BackdropAlpha *BackdropColor *BackdropEnabled",
}
rules.border = {
    ["Border"] = "*BorderSize *BorderStyle *OutlineMode *BorderColor *ThreatFrameColor",
}
rules.outerFrame = {
    ["Outer frame"] = "*OuterFrameSize *OuterFrameColor *OuterFrame",
}
rules.shadow = {
    ["Shadow"] = "*EffectSize *ShadowEnabled",
}
rules.glow = {
    ["Glow"] = "*GlowColor *GlowEnabled *GlowMode *GlowStyle *GlowLines *GlowThickness *GlowSpeed",
}
rules.highlightBorders = {
    ["Border thickness and order"] = "*HighlightBorderSize *SelectionBorder *HighlightPriority *HighlightOrder",
}
rules.targetBorder = {
    ["Target border"] = "*TargetPatternTexture *TargetPatternAlpha *SelectionTargetColor *HighlightTarget *HideTargetBorder",
}
rules.focusBorder = {
    ["Focus border"] = "*FocusPatternTexture *FocusPatternAlpha *SelectionFocusColor *HighlightFocus",
}
rules.mouseoverBorder = {
    ["Mouseover border"] = "*HighlightMouseover *HighlightMouseoverColor *MouseoverBorderSize *MouseoverBorderHideTarget",
}
rules.mouseoverTexture = {
    ["Mouseover texture"] = "*MouseoverTextureEnabled *MouseoverTexture *MouseoverTextureColor *MouseoverTextureAlpha",
}
rules.mouseoverGlow = {
    ["Mouseover glow"] = "*MouseoverGlow *MouseoverGlowStyle *MouseoverGlowColor *MouseoverGlowSize *MouseoverGlowAlpha"
        .. " *MouseoverGlowLines *MouseoverGlowThickness *MouseoverGlowSpeed",
}
rules.mouseoverMarker = {
    ["Mouseover marker"] = "*MouseoverMarkerEnabled *MouseoverMarkerStyle *MouseoverMarkerPosition *MouseoverMarkerSize *MouseoverMarkerColor *MouseoverExcludeTarget",
}
rules.mouseoverPattern = {
    ["Pattern"] = "*HoverPatternEnabled *HoverPatternTexture *HoverPatternAlpha",
}
rules.mouseoverExtras = {
    ["Brighten the health bar under the mouse"] = "*MouseoverHighlight *MouseoverHighlightColor *MouseoverHighlightAlpha",
}
rules.aggroBorder = {
    ["Aggro border"] = "*HighlightAggroColor *HighlightAggro *HighlightAggroOverride",
}
rules.threatFlash = {
    ["Aggro flash"] = "*ThreatFlashColorEnabled *ThreatFlashColor threatSignalMode threatFlash",
}
rules.threatHighlight = {
    ["Aggro highlight"] = "*ThreatHighlightColorEnabled *ThreatHighlightColor threatHighlight",
}
rules.targetScale = {
    ["Bigger plates"] = "targetScaleEnabled targetScalePercent *FocusScaleEnabled *FocusScalePercent *CastingScaleEnabled *CastingScalePercent",
}
rules.visibility = {
    ["Which plates show"] = "plateShowAll plateEnemyMinions plateEnemyPets plateEnemyGuardians plateEnemyTotems plateEnemyMinus"
        .. " plateFriendlyMinions plateFriendlyPets plateFriendlyGuardians plateFriendlyTotems plateOffscreen plateSimpleMinion plateSimpleMinus"
        .. " plateSimpleFriendlyPlayer plateSimpleFriendlyNpc *ContextEnabled *Opacity *Scale *CastVisibility *WorldVisible *DungeonVisible"
        .. " *RaidVisible *PvPVisible enemyPlayerDungeonVisible enemyPlayerRaidVisible enemyHideInHousing enemyHideInCombat enemyHideInGroup"
        .. " enemyHideInInstance enemyHideInVehicle enemyHideMounted enemyHideNoTarget enemyHideOutOfCombat enemyHideOutOfCombatNoTarget"
        .. " enemyHideResting enemyHideSolo enemyHideStealthed enemyShowWhenInjured",
}
rules.opacity = {
    ["Opacity"] = "*FadeHealth *FadeHealthBackground *FadeKeepText *FadeKeepPrediction *FadePower *FadePowerBackground *FadeOutOfCombat"
        .. " *FadeOutOfCombatAlpha *FadeNotInPull *FadeNotInPullAlpha",
}
