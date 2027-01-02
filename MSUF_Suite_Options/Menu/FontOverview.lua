local _, P = ...
local M, Tr = P.M, P.Tr
if not M.RegisterFontOverviewProvider then return end

-- One description per catalog font. Build the editors only for the expanded text.
local Text = {}
Text.__index, Text.guard = Text, P.ProfileGuard
local extra = {
    reputationBar = "outline",
    bags = "itemLevelSize itemCountSize keystoneDungeonSize keystoneLevelSize equipmentSetNameSize upgradeTextSize "
        .. "qualityColor itemLevelColor itemCountColor keystoneDungeonColor keystoneLevelColor equipmentSetNameColor upgradeTextColor",
    lootRolls = "nameSize remainingSize resultSize detailsSize nameQuality nameColor remainingColor resultColor detailsColor countColor participantColor",
    lootWindow = "nameSize subtitleSize countSize nameQuality nameColor subtitleColor countColor",
    playerAuras = "debuffTimerTextSize timerColor countColor",
    objectives = "titleSize entrySize objectiveSize sectionSize forcesTextSize colorStyle titleColor textColor mutedColor completeColor",
    announcements = "titleSize subtitleSize biomeSize subtitleColor zoneColor questColor achievementColor noticeColor scenarioColor levelColor",
    questProgress = "questTitleSize textSize countSize textColor questTitleColor completeColor progressColor",
    flightTimer = "timerFontSize textColor timerColor secondaryTextColor",
    floatingCombatText = "blizzardDamageFont hitColor avoidColor combatColor gainColor powerColor",
    skyriding = "textColor mutedColor", actionTracker = "textColor",
    actionbars = "keybindColor macroColor countColor cooldownColor",
    cooldownManager = "cdColor stackColor keybindColor thresholdColor urgentColor", chat = "highlightColor",
    navigation = "textColor detailColor distanceColor", navigationHUD = "textColor compassColor markerColor distanceColor",
    battleRes = "textColor", selfCombatText = "damageColor healColor alertColor", targetDistance = "color",
    enemyCastStack = "textColor targetColor timerColor", combatStatsHUD = "textColor labelColor leechColor avoidanceColor speedColor",
    mythicKeyShare = "textColor statusColor", combatPetStatus = "missingColor deadColor",
    innervateCue = "textColor subtitleColor", durabilityAlert = "textColor valueColor", groupBloodlust = "textColor lockedColor readyColor",
    loadoutReminder = "textColor warningColor", procAlerts = "textColor stackColor",
    lootToastFilter = "textColor countColor", afkScreen = "textColor mutedColor",
}
local roleFields = {
    ["buffReminders.readyCheckFont"] = "readyCheckCriticalColor",
    ["buffReminders.countFont"] = "raidUnknownColor raidCoveredColor raidMissingColor",
    ["characterExtras.summaryFont"] = "openSocketColor filledSocketColor",
    ["cooldownManager.cdFont"] = "thresholdColor urgentColor",
    ["cooldownManager.assistIconKeyFont"] = "assistIconKeySize",
}
local meter = {
    font = "outline rendering shadowOpacity shadowDistance leftColor rightColor titleColor timerTextColor",
    namesFont = "leftSize leftClassColor leftColor", valuesFont = "rightSize rightClassColor rightColor valueHeat",
    headerFont = "headerFontSize headerTimerSize titleColor", timerFont = "timerSize timerTextColor",
    detailsFont = "leftColor rightColor",
}
local samples = {
    count = "x 12", keybind = "Shift + 4", macro = "Interrupt", cooldown = "1:24",
    infoClock = "21:47", infoCoordinates = "45.2, 63.1", infoFPS = "144 FPS", infoLatency = "32 ms",
    values = "36,420   (22.5%)", timer = "04:32", header = "Damage Done", headerName = "Mapko",
}
local function Add(row, key)
    local rule = row.spec.rules[key]
    if not rule or rule.font or row.seen[key] then return end
    row.seen[key] = true
    local list = rule.color and row.swatches or row.style
    list[#list + 1] = rule
    if not row.sizeKey and key:match("Size$") then row.sizeKey = key end
end
local function Keys(row, words, prefix)
    if not words then return end
    for part in words:gmatch("%S+") do Add(row, (prefix or "") .. part) end
end
local function PlateKeys(row)
    local p = P.Suite.NameplateKinds.KindOf(row.key)
    local text = row.key:sub(#p + 1, -5)
    row.plate, row.part = p, text
    row.side = P.Suite.NameplateKinds.Side[p]
    if text == "Name" then
        row.names = true
        row.formatKey = P.NameplateBarTextures.KeyFor(p, "nameFormattingEnabled")
        Keys(row, "NameSize TextOutline TextRendering TextShadow TextShadowOpacity TextShadowDistance", p)
        Keys(row, "NameClassColor PlateNameClassColor PlateNameTypeColor", p)
    elseif text == "HealthText" then
        Keys(row, "HealthTextSize HealthTextOutline HealthTextRendering HealthTextShadow HealthTextShadowOpacity HealthTextShadowDistance", p)
        row.example = "36,420   (82%)"
    elseif text == "Cast" then
        Keys(row, "CastSize CastTimeSize CastOutline CastTextRendering CastTextShadow CastTextShadowOpacity CastTextShadowDistance", p)
        row.example = "Shadow Bolt   1.7"
    else
        Keys(row, "AuraTimeSize AuraStackSize AuraTextOutline AuraTextRendering AuraTextShadow AuraTextShadowOpacity AuraTextShadowDistance", p)
        row.example = "12s   x3"
    end
    P.NameplateFonts.EachTextColor(p, text, function(color, switch)
        if switch then Add(row, switch) end
        Add(row, color)
    end)
end
local function Describe(row)
    local id, key, prefix = row.mod, row.key, row.prefix
    row.example = samples[prefix] or "Mapko   36,420"
    if id == "damageMeter" and key ~= "font" then row.gate = key .. "Custom"
    elseif id == "actionbars" or id == "cooldownManager" and row.rule.enableKey == key .. "Override" or id == "dataTexts" or id == "chat" or id == "nameplates"
        or id == "bnetToast" or id == "lootToastFilter" or id == "castEnhancements" or id == "groupDeathAlert" or id == "battleRes" then
        row.gate = row.rule.enableKey
    end
    if row.gate and row.gate ~= "styleBubbles" then Add(row, row.gate) end
    if id == "nameplates" then
        PlateKeys(row)
    elseif id == "damageMeter" then
        row.names = key == "namesFont"
        if prefix ~= "" then Keys(row, "Outline Rendering ShadowOpacity ShadowDistance", prefix) end
        Keys(row, meter[key])
    elseif id == "dataTexts" then
        row.bar = tonumber(prefix:match("^bar(%d+)$"))
        if key == "font" then Keys(row, "textOutline customColors labelColor valueClassColor valueColor warningColor")
        else Keys(row, "TextOutline CustomColors LabelColor ValueClassColor ValueColor WarningColor", prefix) end
    elseif id == "chat" and key:match("^bubbleFont") then
        local kind = key:sub(11)
        row.bubble = kind
        row.sizeKey = kind == "" and "bubbleFontSize" or "bubbleSize" .. kind
        Add(row, kind == "" and "bubbleFontSize" or "bubbleSize" .. kind)
        Add(row, kind == "" and "bubbleTextColor" or "bubbleText" .. kind)
        Keys(row, "Outline Rendering Shadow ShadowOpacity ShadowDistance", "bubble" .. kind)
        row.example = "Ready for the next pull?"
    elseif id == "chat" and key == "tabFont" then
        Keys(row, "tabOutline tabRendering tabShadow tabShadowOpacity tabShadowDistance tabClassColor tabActiveColor tabInactiveColor")
    elseif prefix ~= "" then
        Keys(row, "Size Outline Rendering Shadow ShadowOpacity ShadowDistance ClassColor Color", prefix)
        if id == "xpBar" then Keys(row, "separateTextColor customText customBorder") end
    end
    if id ~= "nameplates" and id ~= "damageMeter" then
        Keys(row, "Size Outline Rendering Shadow ShadowOpacity ShadowDistance", key)
    end
    if key == "font" then
        Add(row, "textColor")
        Keys(row, extra[id])
    else
        Keys(row, roleFields[row.id])
    end
    row.seen = nil
end

local function Can(row, rule, explain)
    if row.mod == "dataTexts" and (rule.key == "valueColor" or rule.key:match("^bar%d+ValueColor$")) then
        local switch = row.bar and row.prefix .. "ValueClassColor" or "valueClassColor"
        if P.LinkedText.Get(row.mod, switch) then return false end
    end
    if row.mod == "xpBar" and (rule.key == "customBorder" or rule.key == "customText" or rule.key == "separateTextColor") then
        if P.Get(row.mod, "look") ~= 4 then return false end
        if rule.key ~= "separateTextColor" and rule.key ~= (P.Get(row.mod, "separateTextColor") and "customText" or "customBorder") then
            return false
        end
    end
    return P.RuleEnabled(row.mod, rule, nil, explain, true)
end
local function Active(row)
    local gate = row.gate
    return (not gate or row.binding or P.Get(row.mod, gate) == true) and Can(row, row.rule)
end
local function Effective(row, value)
    local id, key = row.mod, row.key
    if row.shared then return nil, Tr("Nameplates") end
    if row.part == "HealthText" and row.linked then
        if not value or value == "" then return "", Tr("Blizzard default") end
        return value, Tr("Name")
    end
    if row.plate and row.gate and P.Get(id, row.gate) == false or (id == "bnetToast" or id == "lootToastFilter") and not P.Get(id, "suiteFont") then
        return "", Tr("Blizzard default")
    end
    if id == "battleRes" and key == "countFont" and value == "" and P.Get(id, "textOnly") then
        return P.Get(id, "font"), Tr("Text font")
    end
    if (id == "actionbars" or id == "cooldownManager") and row.gate and (not row.own or value == "") then
        return P.Get(id, "font"), id == "actionbars" and Tr("Bar font") or Tr("Shared text style")
    end
    if row.rule.defaultLabel == "Blizzard font" and value == "" then return "", Tr("Blizzard default") end
    if not row.own then
        if (id == "damageMeter" or id == "dataTexts") and key ~= "font" then return P.Get(id, "font"), Tr("Shared text style") end
        if id == "chat" and key:match("^bubbleFont.+") then return P.Get(id, "bubbleFont"), Tr("Bubble font") end
        return nil, Tr("Global Font")
    end
    if value == "__BLIZZARD_CHAT_FONT__" then return value, Tr("Blizzard chat font") end
    if value and value ~= "" then return value, Tr("Custom font") end
    return nil, Tr("Global Font")
end
local function ReadChanges(row)
    row.ownColors, row.ownStyle = false, false
    for _, rule in ipairs(row.swatches) do
        if P.Get(row.mod, rule.key) ~= rule.default and not (row.linked and P.LinkedText.Find(row.mod, rule.key) == row.binding)
            and Can(row, rule) then row.ownColors = true break end
    end
    for _, rule in ipairs(row.style) do
        local key = rule.key
        if key ~= row.gate and P.Get(row.mod, key) ~= rule.default and not (row.linked and P.LinkedText.Find(row.mod, key) == row.binding)
            and Can(row, rule) then
            if key == "valueHeat" or key:find("Color", 1, true) then row.ownColors = true
            else row.ownStyle = true end
            if row.ownColors and row.ownStyle then break end
        end
    end
end
local function ReadName(row)
    local id = row.mod
    if row.plate then
        local config = P.NameplateFonts.Settings(row.plate)
        local state = P.Suite.NameplateText.Compile(config, row.side, row.plate)
        row.nameLook = state
        row.names = config.look ~= 2
        row.sharedNames = row.names and P.NameplateFonts.UsesSharedNames(row.plate)
        row.ownNames = row.names and not row.sharedNames and (config.look ~= 1 or P.Get(id, row.formatKey))
        row.widthLimit = true
        row.shortened = (row.names or row.sharedNames) and config[row.side] == true and state.enabled == true
            and P.Suite.Finite(state.max) and state.max > 0
        row.limit = row.shortened and state.max or nil
        row.example = "Ancient Stone Guardian"
        if row.ownNames then row.custom = true end
    else
        local n, server = P.Get(id, "nameMaxChars"), P.Get(id, "showRealm")
        if row.profile ~= P.Suite.DB or row.epoch ~= P.Suite.Registry.profiles then
            row.profile, row.epoch, row.lastLimit = P.Suite.DB, P.Suite.Registry.profiles, nil
        end
        row.limit, row.shortened = n > 0 and n or nil, n > 0
        if n > 0 then row.lastLimit = n end
        row.ownNames = n ~= row.spec.rules.nameMaxChars.default or server ~= row.spec.rules.showRealm.default
            or n > 0 and P.Get(id, "nameEllipsis") ~= row.spec.rules.nameEllipsis.default
        if row.ownNames then row.custom = true end
        local name = server and "Aeloria-Windrunner" or "Aeloria"
        row.example = n > 0 and #name > n and (name:sub(1, n) .. (P.Get(id, "nameEllipsis") and "..." or "")) or name
    end
end
function Text:read(global, plate)
    local id, key = self.mod, self.key
    if self.plate then
        local kinds = P.Suite.NameplateKinds
        self.nativePlate = P.NameplateFonts.Settings(self.plate).look == kinds.LOOK_BLIZZARD
        if self.nativePlate then
            -- The look owns this text. Leave local choices dormant until
            -- the type is skinned again and route the action to its Look.
            self.unavailable = self.rule.hidden or not P.Available(id)
            self.binding, self.blockedBy = nil, kinds.Key(self.plate, "look")
            self.reason = Tr("Choose a nameplate look other than Blizzard under Look.")
            self.value, self.face, self.caption = "", "", Tr("Blizzard default")
            self.source, self.size, self.limit = self.caption, nil, nil
            self.enabled, self.own, self.linked, self.shared = false, false, false, false
            self.custom, self.ownFace, self.ownStyle, self.ownColors, self.hasColors = false, false, false, false, false
            self.names, self.sharedNames, self.ownNames, self.shortened = false, false, false, false
            return
        end
        self.binding = P.LinkedText.Find(id, key)
        self.gate = self.binding and self.binding.gate or self.rule.enableKey
    end
    local ok, reason, blockedBy = Can(self, self.rule, true)
    self.blockedBy = blockedBy
    self.unavailable = self.rule.hidden or not P.Available(id)
    self.shared = self.plate and self.part ~= "Aura" and P.NameplateFonts.UsesSharedFont(self.plate, self.part)
    self.own = ok and (not self.gate or P.Get(id, self.gate) == true)
    self.linked = self.binding ~= nil and not self.binding:Own()
    self.enabled, self.reason = self.own or self.linked and ok or false, reason
    if not P.Get(id, "enabled") then self.reason = reason or Tr("Module disabled") end
    self.value = self.linked and self.binding:Get(key) or P.Get(id, key)
    local face, source = Effective(self, self.value)
    self.source = source
    self.caption = face == "__BLIZZARD_CHAT_FONT__" and Tr("Blizzard chat font") or nil
    if source == Tr("Blizzard default") then
        self.face, self.caption = "", source
    elseif self.shared and plate then self.face = plate.face
    else self.face = face and face ~= "" and face or global end
    local gate = self.gate and self.spec.rules[self.gate]
    local changedGate = gate and P.Get(id, self.gate) ~= gate.default and Can(self, gate)
    self.ownFace = not self.shared and (changedGate or self.own and self.value ~= "")
    ReadChanges(self)
    self.custom = self.ownFace or self.ownStyle or self.ownColors or false
    if self.value ~= "" and not self.enabled and not self.reason then self.reason = Tr("Saved font is inactive") end
    self.hasColors = false
    for _, rule in ipairs(self.swatches) do
        if Can(self, rule) then self.hasColors = true break end
    end
    if self.sizeKey then self.size = P.Get(id, self.sizeKey) end
    if self.plate and self.part ~= "Aura" and P.NameplateFonts.UsesSharedFont(self.plate) then
        local override = P.Suite.NameplateText.SizeOverrides[self.sizeKey]
        local size = override and P.Get(id, override) or 0
        self.size = size
        self.ownStyle = size > 0 or self.ownStyle
        self.ownColors = self.ownColors or self.part == "Name" and P.Get(id, self.plate .. "NameColorEnabled")
        if self.part == "Cast" then
            local time = self.spec.rules[self.plate .. "CastTimeSize"]
            if time and P.Get(id, time.key) > 0 and Can(self, time) then self.ownStyle = true end
        end
        self.custom = self.ownFace or self.ownStyle or self.ownColors or false
    elseif self.bubble and not self.own then self.size = P.Get(id, "bubbleFontSize")
    elseif id == "battleRes" and key == "countFont" and self.size == 0 then
        self.size = P.Get(id, "textOnly") and P.Get(id, "fontSize") or 22
    end
    if self.part == "Name" or self.names then ReadName(self) end
end
-- Resolve typography only for visible examples. Use the same module choices as their native text.
local BAR_OUTLINE = { "OUTLINE", "THICKOUTLINE", "", "MONOCHROME,OUTLINE" }
local OUTLINE = { "", "OUTLINE", "THICKOUTLINE", "MONOCHROME,OUTLINE" }
local METER_OUTLINE = { "", "OUTLINE", "THICKOUTLINE", "", "OUTLINE", "THICKOUTLINE" }
local XP_OUTLINE = { false, "", "OUTLINE", "THICKOUTLINE" }
local function PlateSample(row)
    local c, kind = P.NameplateFonts.Settings(row.plate), row.side
    local text = P.Suite.NameplateText
    if row.part == "Aura" then
        local outline, rendering, shadow, opacity, distance = P.Suite.PrefixedTextArgs(c, "auraText")
        row.flags = P.S.FontFlags(outline, rendering)
        row.shadow, row.shadowAlpha, row.distance = shadow and rendering ~= P.Suite.FontRendering.SLUG, opacity / 100, distance
        row.r, row.g, row.b = P.Suite.RGB(c.auraTimeColor)
        return
    end
    local prefix = row.part == "Cast" and kind .. "Cast" or kind
    local look = row.nameLook
    local shared = look and look.shared or text.Shared(c)
    local style = text.FontStyle(c, prefix, shared)
    row.alpha = shared and shared.textColor.a or nil
    if row.part == "HealthText" then
        style = text.HealthStyle(c, kind, shared, style)
    end
    row.size, row.flags, row.shadow = style.size, style.flags or "", style.shadow
    if row.part == "HealthText" then row.size = style.healthSize end
    row.shadowAlpha, row.distance = style.shadowAlpha, style.shadowX
    if row.part == "Name" and P.Get(row.mod, row.plate .. "NameColorEnabled") then
        row.r, row.g, row.b = P.Suite.RGB(P.Get(row.mod, row.plate .. "NameColor"))
    elseif look and shared and look.colorPainter and look.colorPainter.SampleColor then
        -- Use the same player/NPC sample as the local nameplate preview.
        look.MSUFSpec, look.sampleNPC, look._msufPortraitSampleClass = shared, kind == "enemy", "WARRIOR"
        local r, g, b, a = look.colorPainter.SampleColor(look, look.sampleNPC and "enemy" or nil)
        if text.FiniteColor(r, g, b, a) then row.r, row.g, row.b, row.alpha = r, g, b, a end
    elseif row.part == "HealthText" and c[kind .. "HealthTextColorEnabled"] then
        row.r, row.g, row.b = P.Suite.RGB(c[kind .. "HealthTextColor"])
    elseif row.part == "Cast" and c[kind .. "CastTextColorEnabled"] then
        row.r, row.g, row.b = P.Suite.RGB(c[kind .. "CastTextColor"])
    elseif shared then row.r, row.g, row.b = shared.textColor.r, shared.textColor.g, shared.textColor.b end
end
local function PlayerClassRGB()
    if P.S.ClassRGB then
        local _, class = UnitClass("player")
        if P.Suite.Public(class) then
            local r, g, b = P.S.ClassRGB(class)
            if r then return r, g, b end
        end
    end
    local rgb = M.GlobalFontsParts.PlayerClassColorPreview()
    return rgb[1], rgb[2], rgb[3]
end
local function ChatSample(row, c)
    local prefix, color = "font"
    if row.bubble then
        local perKind = row.bubble ~= "" and row.own
        prefix = perKind and "bubble" .. row.bubble or "bubble"
        color = perKind and c["bubbleText" .. row.bubble] or c.bubbleTextColor
    elseif row.key == "tabFont" then
        prefix = "tab"
        if c.tabClassColor then row.r, row.g, row.b = PlayerClassRGB() else color = c.tabActiveColor end
    end
    local mode, effect = c[prefix .. "Outline"], c[prefix .. "Shadow"]
    local native = prefix == "tab" and effect == 1
    return mode == 4 and "" or OUTLINE[mode], c[prefix .. "Rendering"], native or effect == 2,
        native and 100 or c[prefix .. "ShadowOpacity"], native and 1 or c[prefix .. "ShadowDistance"], color
end

local function BarSample(row, c)
    local custom = row.key ~= "font" and (not row.gate or row.own)
    local base = custom and row.key or "font"
    local outlines = custom and row.mod ~= "actionbars" and OUTLINE or BAR_OUTLINE
    local color = row.prefix ~= "" and c[row.prefix .. "Color"] or nil
    if row.mod == "cooldownManager" and (not color or color == "") then color = c.cdColor end
    return outlines[c[base .. "Outline"]], c[base .. "Rendering"], c[base .. "Shadow"],
        c[base .. "ShadowOpacity"], c[base .. "ShadowDistance"], color
end

function Text:sample()
    self.r, self.g, self.b, self.shadow, self.shadowAlpha, self.distance = nil, nil, nil, nil, nil, nil
    if self.nativePlate then self.flags, self.alpha = "", nil return end
    if self.plate then return PlateSample(self) end
    local id, prefix = self.mod, self.prefix
    local c = P.S.Config(id)
    local outline, rendering, shadow, opacity, distance, color
    rendering, shadow, opacity, distance = c.fontRendering, c.fontShadow, c.fontShadowOpacity, c.fontShadowDistance
    if id == "actionbars" or id == "bags" or id == "cooldownManager" or id == "buffReminders" then
        outline, rendering, shadow, opacity, distance, color = BarSample(self, c)
    elseif id == "dataTexts" then
        local style = P.Suite.DataTextEffectiveStyle(c, self.bar)
        outline, rendering, shadow = BAR_OUTLINE[style.textOutline], style.fontRendering, style.fontShadow
        self.size = style.fontSize
        if style.valueClassColor then self.r, self.g, self.b = PlayerClassRGB() else color = style.valueColor end
        opacity, distance = style.fontShadowOpacity, style.fontShadowDistance
    elseif id == "damageMeter" then
        local custom = self.gate and self.own
        local mode = custom and c[prefix .. "Outline"] or c.outline
        outline = METER_OUTLINE[mode]
        rendering = custom and c[prefix .. "Rendering"] or c.rendering
        shadow, opacity, distance = mode == 1 or mode == 5 or mode == 6, c.shadowOpacity, c.shadowDistance
        if custom then
            local amount, offset = c[prefix .. "ShadowOpacity"], c[prefix .. "ShadowDistance"]
            if amount and amount > 0 then opacity = amount end
            if offset and offset > 1 then distance = offset - 1 end
        end
        if prefix == "values" and c.valueHeat then
            -- The sample is 22.5% of the leading value (step 22 in DamageMeter/Styling).
            self.r, self.g, self.b = 1, .32 + .014 * 22, .35
        elseif prefix == "names" and c.leftClassColor or prefix == "values" and c.rightClassColor then
            self.r, self.g, self.b = PlayerClassRGB()
        elseif prefix == "names" then color = c.leftColor
        elseif prefix == "values" then color = c.rightColor
        elseif prefix == "header" then color = c.titleColor
        elseif prefix == "timer" then color = c.timerTextColor end
    elseif id == "minimap" then
        outline, rendering = OUTLINE[c[prefix .. "Outline"]], c[prefix .. "Rendering"]
        shadow, opacity, distance = c[prefix .. "Shadow"], c[prefix .. "ShadowOpacity"], c[prefix .. "ShadowDistance"]
        if c[prefix .. "ClassColor"] then self.r, self.g, self.b = PlayerClassRGB() else color = c[prefix .. "Color"] end
    elseif id == "chat" then
        outline, rendering, shadow, opacity, distance, color = ChatSample(self, c)
    elseif id == "reputationBar" then
        outline = XP_OUTLINE[c.outline] or "OUTLINE"
        if self.size == 0 then self.size = math.max(8, math.min(11, c.height - 2)) end
        color = c.textColor
    elseif id == "xpBar" then
        outline = XP_OUTLINE[c[prefix .. "Outline"]] or (prefix == "levelText" or prefix == "xpText"
            or prefix == "percentText") and "OUTLINE" or ""
        if self.size == 0 then self.size = prefix == "percentText" and c.displayStyle == 2 and 20 or 11 end
        outline, rendering, shadow, opacity, distance = P.Suite.PrefixedTextArgs(c, prefix, outline)
        color = c[prefix .. "Color"]
        if (not color or color == "") and c.look == 4 then color = c.separateTextColor and c.customText or c.customBorder end
    elseif prefix ~= "" and c[prefix .. "Outline"] then
        outline, rendering, shadow, opacity, distance = P.Suite.PrefixedTextArgs(c, prefix)
        color = c[prefix .. "Color"]
    elseif c.fontOutline then
        outline, rendering, shadow, opacity, distance = P.Suite.HUDTextArgs(c)
        color = c.textColor
    end
    self.flags = P.S.FontFlags(outline, rendering)
    self.shadow = shadow == true and rendering ~= P.Suite.FontRendering.SLUG
    self.shadowAlpha, self.distance = (opacity or 100) / 100, distance
    if not color and not self.r and self.swatches[1] and Can(self, self.swatches[1]) then color = c[self.swatches[1].key] end
    if color == "" then
        local rule = self.spec.rules[prefix .. "Color"] or self.swatches[1]
        if rule and rule.resolveColor then self.r, self.g, self.b = rule.resolveColor() end
    elseif type(color) == "string" then self.r, self.g, self.b = P.Suite.RGB(color) end
end
function Text:savedValue() return P.Get(self.mod, self.key) end
function Text:values()
    if not P.LoadEditors(true) then return {} end
    return P.RuleRow("opt_fonts", self.mod, self.rule).values()
end
function Text:set(value)
    if Active(self) and P.LoadEditors(true) then P.RuleRow("opt_fonts", self.mod, self.rule).set(value or "") end
end
function Text:open()
    local page, bridge = self.spec.page, M.SearchBridge
    if bridge and bridge.OpenSearchTarget then
        local key = self.blockedBy or self.key
        local target = P.Meta(page, self.mod, key, "setting")
        target.settingKey = "msufsuite." .. self.mod .. "." .. key
        local called, opened = bridge.OpenSearchTarget(page, "", nil, nil, {}, target)
        if called and opened then return end
    end
    M.SelectPage(page)
end
function Text:colors()
    local targets = {}
    if self.nativePlate then return targets end
    local function Relevant(rule) return Can(self, rule) end
    for _, rule in ipairs(self.swatches) do
        if Relevant(rule) then
            local color = P.RuleColorTarget(self.mod, rule, nil, Relevant)
            if self.mod == "xpBar" and rule.key == "customBorder" then color.label = Tr("Border and text") end
            targets[#targets + 1] = color
        end
    end
    return targets
end

local function Field(row, fields, rule)
    if not rule then return end
    local f = P.RuleRow("opt_fonts", row.mod, rule)
    if not f then return end
    f.id = row.id .. "." .. rule.key
    f.enabled = function() return Can(row, rule) end
    fields[#fields + 1] = f
    return f
end
local function MeterNames(row, fields)
    local rules = row.spec.rules
    local function Limited() return P.Get(row.mod, "nameMaxChars") > 0 end
    fields[#fields + 1] = {
        label = Tr("Name Shortening"), kind = "toggle", get = Limited,
        enabled = function() return Can(row, rules.nameMaxChars) end,
        set = function(on)
            if Limited() then row.lastLimit = P.Get(row.mod, "nameMaxChars") end
            P.Set(row.mod, "nameMaxChars", on and (row.lastLimit or 12) or 0)
        end,
    }
    if Limited() then
        local length = Field(row, fields, rules.nameMaxChars)
        length.min, length.label = 1, Tr("Max characters")
        Field(row, fields, rules.nameEllipsis)
    end
    Field(row, fields, rules.showRealm)
end
local function PlateNames(row, fields)
    local rules = row.spec.rules
    local link = P.LinkedText.Find(row.mod, row.formatKey)
    if link then
        local mode = row.plate .. "NameFormat"
        fields[1] = {
            id = row.id .. ".format", label = Tr("Name format"), kind = "dropdown",
            values = { { value = 0, text = Tr("Nameplates") }, { value = 1, text = Tr("Full name") },
                { value = 2, text = Tr("Shorten") } },
            enabled = function() return link:Can(mode, false, true) end,
            get = function() return link:Own() and link:Get(mode) or 0 end,
            set = function(v)
                if v == 0 then link:Set(link.gate, false, false, true)
                else link:Set(mode, v, false, true) end
            end,
        }
        if link:Get(mode) == 2 then Field(row, fields, rules[row.plate .. "NameMaxChars"]) end
        return
    end
    Field(row, fields, rules[row.formatKey])
    if not P.Get(row.mod, row.formatKey) then return end
    Field(row, fields, rules[row.plate .. "NameFormat"])
    if row.limit then Field(row, fields, rules[row.plate .. "NameMaxChars"]) end
end
function Text:fields()
    local fields = {}
    if self.nativePlate or not P.LoadEditors(true) then return fields end
    if self.names then
        if self.plate then PlateNames(self, fields) else MeterNames(self, fields) end
        fields.nameCount = #fields
    end
    fields.owner = P.FontEditing.Owner(self)
    local meter = self.mod == "damageMeter"
    local colors = meter and (self.prefix == "values" or self.prefix == "names")
    for _, rule in ipairs(self.style) do
        local key = rule.key
        local mode = colors and (key == "leftClassColor" or key == "rightClassColor" or key == "valueHeat")
        local hidden = (key:match("[Ss]hadowOpacity$") or key:match("[Ss]hadowDistance$")) and not Can(self, rule)
        if not (fields.owner and (key == self.gate or key == self.rule.enableKey) or mode or hidden) then
            local field = Field(self, fields, rule)
            if meter and key:match("[Rr]endering$") then
                local shadow = P.MeterText.ShadowField(key, true)
                shadow.id = self.id .. ".shadow"
                fields[#fields + 1] = shadow
            elseif meter and key:match("Size$") and field and not fields.localStart then fields.localStart = #fields end
        end
    end
    if colors then fields[#fields + 1] = P.MeterText.ColorMode(self.prefix == "values", self.id, true) end
    return fields
end

local function Label(id, rule)
    local label = Tr(rule.label)
    local section = rule.sectionTitle
    if id == "nameplates" then
        local name = rule.key:match("^friendlyNpc") and "Friendly NPC" or rule.key:match("^friendly") and "Friendly"
            or rule.key:match("^enemy") and "Enemy" or "Neutral"
        local kind = rule.key:match("NameFont$") and "Name" or rule.key:match("CastFont$") and "Castbar"
            or rule.key:match("HealthTextFont$") and "Health text" or "Auras"
        return Tr(name) .. "  /  " .. Tr(kind)
    end
    if not section or section == "" or id == "xpBar" then return label end
    return (rule.label == "Font" or rule.label == "Text font") and Tr(section) or label
end
-- Skinning and Tooltips share native Blizzard text settings. Resolving their bindings is the
-- only operation here that needs the skin engine, and happens on an explicit edit.
local Appearance = {}
Appearance.__index, Appearance.guard = Appearance, P.ProfileGuard
local tipFields = { "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }
local tipOutlines = { "", "", "OUTLINE", "THICKOUTLINE" }
function Appearance:sample()
    if not self.tooltip then return end
    self.flags, self.shadow = "", false
    if not self.size then return end
    local get = P.Suite.Tooltips.ItemTooltipCard.Setting
    local rendering = get(self.prefix .. "Rendering")
    self.flags = P.S.FontFlags(tipOutlines[get(self.prefix .. "Outline")], rendering)
    self.shadow = get(self.prefix .. "Shadow") == 2 and rendering ~= P.Suite.FontRendering.SLUG
    self.shadowAlpha = (get(self.prefix .. "ShadowOpacity") or 100) / 100
    self.distance = get(self.prefix .. "ShadowDistance") or 1
end
function Appearance:read(global)
    local skin
    if not self.tooltip then skin = P.Suite.Skin.LoadedEngine() end
    if skin and not skin.DB then skin = nil end
    local tips = P.Suite.Tooltips
    local t, card = skin and skin.Typography, tips and tips.ItemTooltipCard
    self.path, self.caption, self.reason, self.value = nil, Tr("Blizzard default"), nil, ""
    self.size, self.r, self.g, self.b, self.alpha = nil, nil, nil, nil, nil
    self.ready = self.tooltip and card ~= nil or not self.tooltip and t ~= nil
    self.hasColors, self.custom, self.enabled = self.tooltip and self.ready, false, false
    self.face, self.source = "", Tr("Blizzard default")
    self.ownFace, self.ownStyle, self.ownColors = false, false, false
    if not self.ready then self.caption = Tr("Open settings") return end
    if self.tooltip then
        self.value = card.Setting(self.prefix .. "Font") or ""
        -- A default face can still have local styling. Match the tooltip's
        -- legacy value switch only while there is no explicit format.
        local visible
        if self.prefix == "unitPowerText" then
            visible = card.Setting("unitPower") and card.Setting("unitValueText")
        else
            local mode = card.Setting("unitHealthTextFormat")
            if mode == "" then mode = card.Setting("unitValueText") and "value" or "off" end
            visible = mode ~= "off" and card.Setting("unitHealth") == "show"
        end
        self.enabled, self.hasColors = visible == true, visible == true
        if visible then
            self.face = self.value
            self.custom = self.value ~= ""
            self.ownFace = self.custom
            if self.custom then self.source, self.caption = Tr("Custom font"), nil end
            local defaults = tips.Defaults.theme.tooltipLayout
            local color = defaults[self.prefix .. "Color"]
            local r, g, b, a = card.UnitBarColor(self.prefix .. "Color")
            self.size = card.Setting(self.prefix .. "Size")
            self.r, self.g, self.b, self.alpha = r, g, b, a
            self.ownStyle = self.size ~= defaults[self.prefix .. "Size"]
            for _, suffix in ipairs(tipFields) do
                local key = self.prefix .. suffix
                if card.Setting(key) ~= defaults[key] then self.ownStyle = true break end
            end
            self.ownColors = r ~= color[1] or g ~= color[2] or b ~= color[3] or a ~= color[4]
            self.custom = self.custom or self.ownStyle or self.ownColors
        end
    else
        self.value = t.GetSelection()
        local status = t.GetStatus()
        self.enabled = skin.DB.enabled == true and skin.DB.blizzardWindowsEnabled ~= false and status.enabled
        self.custom = self.enabled and not status.error
        self.ownFace = self.custom
        self.reason = status.error or (not self.enabled and Tr("Module disabled") or nil)
        if self.custom then
            self.face = self.value == "msuf" and global or self.value
            self.path = t.GetSelectionPath(self.value)
            self.caption = t.GetSelectionLabel(self.value)
            self.source = self.value == "msuf" and Tr("Global Font") or Tr("Custom font")
        end
    end
end
function Appearance:prepare()
    if not P.LoadEditors(true) then return end
    if self.tooltip then
        self.dropdown = P.TooltipRows.Card(P.Suite.TooltipAppearance.Engine(), self.prefix .. "Font")
        return
    end
    local skin = P.SkinPageKit.Engine()
    if skin and skin.Typography then
        self.rows = P.SkinPageKit.FontRows(skin)
        self.dropdown = self.rows[2]
    end
end
function Appearance:values()
    self:prepare()
    if not self.dropdown then return {} end
    return self.dropdown.values()
end
function Appearance:set(value)
    if self.enabled and self.dropdown and not P.Combat() then self.dropdown.set(value) end
end
function Appearance:colors()
    if not self.hasColors then return {} end
    self:prepare()
    return { P.TooltipRows.ColorTarget(P.Suite.Tooltips, self.prefix .. "Color") }
end
local function CanEdit() return not P.Combat() end
function Appearance:fields()
    local fields = {}
    if self.tooltip and self.ready and self.size ~= nil then
        local tips, key = P.Suite.Tooltips, self.prefix .. "Size"
        local card = tips.ItemTooltipCard
        local low, high = card.Range(key)
        fields[1] = {
            id = self.id .. "." .. key, label = Tr("Font size"), kind = "slider",
            min = low, max = high, step = 1, enabled = CanEdit,
            get = function() return card.Setting(key) end,
            set = function(value) return P.TooltipRows.Edit(tips, "Font size", key, value) end,
        }
        local engine = P.Suite.TooltipAppearance.Engine()
        for _, suffix in ipairs(tipFields) do
            local name = self.prefix .. suffix
            local field = P.TooltipRows.Card(engine, name)
            field.id = self.id .. "." .. name
            if field.kind == "number" then field.kind = "slider" end
            if suffix == "ShadowOpacity" or suffix == "ShadowDistance" then
                field.enabled = function()
                    return CanEdit() and card.Setting(self.prefix .. "Rendering") ~= P.Suite.FontRendering.SLUG
                        and card.Setting(self.prefix .. "Shadow") == 2
                end
                if field.enabled() then fields[#fields + 1] = field end
            else
                field.enabled = CanEdit
                fields[#fields + 1] = field
            end
        end
    elseif self.rows then
        for _, row in ipairs(self.rows) do
            if row.kind == "toggle" then
                row.enabled = CanEdit
                fields[#fields + 1] = row
            end
        end
    end
    return fields
end
function Appearance:open()
    M.SelectPage(self.tooltip and "suite_tooltips" or "suite_skin")
end
local function SkinRows(rows)
    rows[#rows + 1] = setmetatable({ id = "skin.blizzard", group = Tr("Skinning"), label = Tr("Blizzard UI") }, Appearance)
    rows[#rows + 1] = setmetatable({ id = "tooltips.health", group = Tr("Tooltips"),
        tooltip = true, prefix = "unitHealthText", label = Tr("Unit health text"), example = "36,420 / 41,800" }, Appearance)
    rows[#rows + 1] = setmetatable({ id = "tooltips.power", group = Tr("Tooltips"),
        tooltip = true, prefix = "unitPowerText", label = Tr("Power text"), example = "7,200 / 9,000" }, Appearance)
end

local function SharedNameStatus()
    P.ForgetAvailability()
    local kinds = P.Suite.NameplateKinds
    for _, kind in ipairs(kinds.List) do
        local cfg = P.NameplateFonts.Settings(kind)
        if cfg[kinds.Side[kind]] and P.NameplateFonts.UsesSharedNames(kind) then return end
    end
    return Tr("No active nameplate type uses the shared width. Candies has its own settings. Blizzard controls its own names.")
end
local function AddText(rows, id, spec, rule, name)
    local row = setmetatable({
        id = id .. "." .. rule.key, key = rule.key, mod = id, rule = rule, spec = spec,
        label = name or Label(id, rule), group = Tr(spec.title), prefix = rule.key:match("^(.*)Font$") or "",
        seen = {}, style = {}, swatches = {},
    }, Text)
    Describe(row)
    if row.gate or row.plate then row.binding = P.LinkedText.Find(id, row.key) end
    if row.plate then
        row.parentId = "nameplates"
    elseif row.binding and row.bubble then
        row.parentId = "chat.bubbleFont"
    elseif row.binding and row.key ~= "font" then
        row.parentId = id .. ".font"
    end
    local terms = { rule.key, Tr(rule.label) }
    if id == "damageMeter" and row.names then terms[#terms + 1] = Tr(spec.rules.showRealm.label) .. " realm" end
    for _, list in ipairs({ row.style, row.swatches }) do
        for _, field in ipairs(list) do
            terms[#terms + 1] = field.key
            terms[#terms + 1] = Tr(field.label)
        end
    end
    row.search = table.concat(terms, " ")
    rows[#rows + 1] = row
end

local function Collect(rows, plate)
    if plate then plate.nameStatus = SharedNameStatus end
    P.ForgetAvailability()
    local config = P.S.Config("dataTexts")
    local bars, names = P.Suite.DataTextBarIDs(config), {}
    for _, id in ipairs(P.order) do
        local spec = P.catalog[id]
        for _, rule in ipairs(spec.controls) do
            if rule.font and not (id == "dataTexts" and rule.key:match("^bar%d+Font$")) then
                AddText(rows, id, spec, rule)
            end
        end
        if id == "dataTexts" then
            -- Only configured bars exist. Rules beyond the initial three are lazy.
            for _, bar in ipairs(bars) do
                local prefix = "bar" .. bar
                local name = config[prefix .. "Name"]
                names[bar] = name
                AddText(rows, id, spec, spec.rules[prefix .. "Font"], name and name ~= "" and name or nil)
            end
        end
    end
    SkinRows(rows)
    return function()
        local current = P.S.Config("dataTexts")
        local ids = P.Suite.DataTextBarIDs(current)
        if #ids ~= #bars then return true end
        for i, id in ipairs(ids) do
            if bars[i] ~= id or names[id] ~= current["bar" .. id .. "Name"] then return true end
        end
    end
end
M.RegisterFontOverviewProvider("suite", Collect)
