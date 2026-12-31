local _, P = ...
local M, Tr = P.M, P.Tr
if not M.RegisterFontOverviewProvider then return end

-- One description per catalog font. Build the editors only for the expanded text.
local Text = {}
Text.__index, Text.guard = Text, P.ProfileGuard
local extra = {
    bags = "itemLevelSize itemCountSize keystoneDungeonSize keystoneLevelSize equipmentSetNameSize upgradeTextSize",
    lootRolls = "nameSize remainingSize resultSize timerSize buttonsSize detailsSize",
    lootWindow = "nameSize subtitleSize countSize", playerAuras = "debuffTimerTextSize",
    objectives = "titleSize entrySize objectiveSize sectionSize forcesTextSize titleColor textColor mutedColor completeColor",
    announcements = "titleSize subtitleSize subtitleColor zoneColor questColor achievementColor noticeColor scenarioColor",
    questProgress = "questTitleSize textSize countSize textColor questTitleColor completeColor",
    flightTimer = "timerFontSize textColor timerColor secondaryTextColor",
    floatingCombatText = "blizzardDamageFont hitColor avoidColor combatColor gainColor powerColor",
    skyriding = "textColor mutedColor", actionTracker = "textColor",
    cooldownManager = "textColor countColor cooldownColor", navigation = "completeColor",
}
local meter = {
    font = "outline rendering shadowOpacity shadowDistance",
    namesFont = "leftSize leftClassColor leftColor", valuesFont = "rightSize rightClassColor rightColor",
    headerFont = "headerFontSize headerTimerSize titleColor", timerFont = "timerSize timerTextColor",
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
        Keys(row, "NameSize TextOutline TextShadow NameColorEnabled NameColor NameClassColor PlateNameClassColor PlateNameTypeColor", p)
    elseif text == "Cast" then
        Keys(row, "CastSize CastTimeSize CastOutline CastTextShadow", p)
        row.example = "Shadow Bolt   1.7"
    else
        Keys(row, "AuraTimeSize AuraStackSize AuraTextOutline AuraTimeColor AuraStackColor", p)
        row.example = "12s   x3"
    end
end
local function Describe(row)
    local id, key, prefix = row.mod, row.key, row.prefix
    row.example = samples[prefix] or "Mapko   36,420"
    if id == "damageMeter" and key ~= "font" then row.gate = key .. "Custom"
    elseif id == "actionbars" or id == "dataTexts" or id == "chat" or id == "nameplates" or id == "bnetToast" then
        row.gate = row.rule.enableKey
    end
    if row.gate and row.gate ~= "styleBubbles" then Add(row, row.gate) end
    if id == "nameplates" then
        PlateKeys(row)
    elseif id == "damageMeter" then
        row.names = key == "namesFont"
        if prefix ~= "" then Keys(row, "Outline Rendering", prefix) end
        Keys(row, meter[key])
    elseif id == "dataTexts" then
        row.bar = tonumber(prefix:match("^bar(%d+)$"))
        if key == "font" then Keys(row, "textOutline labelColor valueClassColor valueColor warningColor")
        else Keys(row, "TextOutline LabelColor ValueClassColor ValueColor WarningColor", prefix) end
    elseif id == "chat" and key:match("^bubbleFont") then
        local kind = key:sub(11)
        row.bubble = kind
        row.sizeKey = kind == "" and "bubbleFontSize" or "bubbleSize" .. kind
        Add(row, kind == "" and "bubbleFontSize" or "bubbleSize" .. kind)
        Add(row, kind == "" and "bubbleTextColor" or "bubbleText" .. kind)
        row.example = "Ready for the next pull?"
    elseif id == "chat" and key == "tabFont" then
        Keys(row, "tabClassColor tabActiveColor tabInactiveColor")
    elseif prefix ~= "" then
        Keys(row, "Size Outline Rendering Shadow ShadowOpacity ShadowDistance ClassColor Color", prefix)
        if id == "xpBar" then Keys(row, "separateTextColor customText customBorder") end
    end
    if id ~= "nameplates" and id ~= "damageMeter" then
        Keys(row, "Size Outline Rendering Shadow ShadowOpacity ShadowDistance", key)
    end
    if key == "font" then Keys(row, extra[id]) end
    row.seen = nil
end

local function Can(row, rule, explain)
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
    return (not gate or P.Get(row.mod, gate) == true) and Can(row, row.rule)
end
local function Effective(row, value)
    local id, key = row.mod, row.key
    if row.shared then return nil, Tr("Nameplates") end
    if row.plate and row.gate and P.Get(id, row.gate) == false or id == "bnetToast" and not P.Get(id, "suiteFont") then
        return "", Tr("Blizzard default")
    end
    if id == "battleRes" and key == "countFont" and value == "" and P.Get(id, "textOnly") then
        return P.Get(id, "font"), Tr("Text font")
    end
    if id == "actionbars" and row.gate and (not row.own or value == "") then return P.Get(id, "font"), Tr("Bar font") end
    if not row.own then
        if (id == "damageMeter" or id == "dataTexts") and key ~= "font" then return P.Get(id, "font"), Tr("Shared text style") end
        if id == "chat" and key:match("^bubbleFont.+") then return P.Get(id, "bubbleFont"), Tr("Bubble font") end
        return nil, Tr("Global Font")
    end
    if value == "__BLIZZARD_CHAT_FONT__" then return value, Tr("Blizzard chat font") end
    if value and value ~= "" then return value, Tr("Custom font") end
    return nil, Tr("Global Font")
end
local function Different(row, rules)
    for _, rule in ipairs(rules) do
        if rule.key ~= row.gate and P.Get(row.mod, rule.key) ~= rule.default and Can(row, rule) then return true end
    end
end
local function ReadName(row)
    local id = row.mod
    if row.plate then
        row.names = P.NameplateFonts.Settings(row.plate).look == 1
        local limited = row.names and P.Get(id, row.formatKey) and P.Suite.NameplateText.Limited(P.Get(id, row.plate .. "NameFormat"))
        row.limit = limited and P.Get(id, row.plate .. "NameMaxChars") or nil
        row.example = "Ancient Stone Guardian"
        if row.names and P.Get(id, row.formatKey) then row.custom = true end
    else
        local n, server = P.Get(id, "nameMaxChars"), P.Get(id, "showRealm")
        if row.profile ~= P.Suite.DB or row.epoch ~= P.Suite.Registry.profiles then
            row.profile, row.epoch, row.lastLimit = P.Suite.DB, P.Suite.Registry.profiles, nil
        end
        if n > 0 then row.lastLimit = n end
        if n ~= row.spec.rules.nameMaxChars.default or server ~= row.spec.rules.showRealm.default
            or n > 0 and P.Get(id, "nameEllipsis") ~= row.spec.rules.nameEllipsis.default then row.custom = true end
        local name = server and "Aeloria-Windrunner" or "Aeloria"
        row.example = n > 0 and #name > n and (name:sub(1, n) .. (P.Get(id, "nameEllipsis") and "..." or "")) or name
    end
end
function Text:read(global, plate)
    local id, key = self.mod, self.key
    local ok, reason, blockedBy = Can(self, self.rule, true)
    self.blockedBy = blockedBy
    self.unavailable = self.rule.hidden or not P.Available(id)
    self.shared = self.plate and self.part ~= "Aura" and P.NameplateFonts.UsesSharedFont(self.plate)
    self.own = ok and (not self.gate or P.Get(id, self.gate) == true)
    self.enabled, self.reason = self.own, reason
    if not P.Get(id, "enabled") then self.reason = reason or Tr("Module disabled") end
    self.value = P.Get(id, key)
    local face, source = Effective(self, self.value)
    self.source = source
    self.caption = face == "__BLIZZARD_CHAT_FONT__" and Tr("Blizzard chat font") or nil
    if source == Tr("Blizzard default") then
        self.face, self.caption = "", source
    elseif self.shared and plate then self.face = plate.face
    else self.face = face and face ~= "" and face or global end
    local gate = self.gate and self.spec.rules[self.gate]
    local changedGate = gate and P.Get(id, self.gate) ~= gate.default and Can(self, gate)
    self.custom = changedGate or self.own and self.value ~= "" or Different(self, self.style) or Different(self, self.swatches) or false
    if self.value ~= "" and not self.own and not self.reason then self.reason = Tr("Saved font is inactive") end
    self.hasColors = false
    for _, rule in ipairs(self.swatches) do
        if Can(self, rule) then self.hasColors = true break end
    end
    if self.sizeKey then self.size = P.Get(id, self.sizeKey) end
    if self.shared then
        local override = P.Suite.NameplateText.SizeOverrides[self.sizeKey]
        local size = override and P.Get(id, override) or 0
        self.size = size
        self.custom = size > 0 or self.part == "Name" and (P.Get(id, self.plate .. "NameColorEnabled")
            or Different(self, self.swatches)) or false
        if self.part == "Cast" then
            local time = self.spec.rules[self.plate .. "CastTimeSize"]
            if time and P.Get(id, time.key) > 0 and Can(self, time) then self.custom = true end
        elseif self.part == "Name" then
            for _, rule in ipairs(self.style) do
                if rule.key:find("Color", 1, true) and P.Get(id, rule.key) ~= rule.default and Can(self, rule) then
                    self.custom = true
                end
            end
        end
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
        row.flags = P.Suite.NameplateStyle.FontFlags(c[kind .. "AuraTextOutline"])
        row.r, row.g, row.b = P.Suite.RGB(c[kind .. "AuraTimeColor"])
        return
    end
    local prefix = row.part == "Cast" and kind .. "Cast" or kind
    local style = text.FontStyle(c, prefix, text.Shared(c))
    row.size, row.flags, row.shadow = style.size, style.flags, style.shadow
    row.shadowAlpha, row.distance = style.shadowAlpha, style.shadowX
    if row.part == "Name" and P.Get(row.mod, row.plate .. "NameColorEnabled") then
        row.r, row.g, row.b = P.Suite.RGB(P.Get(row.mod, row.plate .. "NameColor"))
    elseif style.color then row.r, row.g, row.b = style.color.r, style.color.g, style.color.b end
end
function Text:sample()
    self.r, self.g, self.b, self.shadow, self.shadowAlpha, self.distance = nil, nil, nil, nil, nil, nil
    if self.plate then return PlateSample(self) end
    local id, prefix = self.mod, self.prefix
    local c = P.S.Config(id)
    local outline, rendering, shadow, opacity, distance, color
    rendering, shadow, opacity, distance = c.fontRendering, c.fontShadow, c.fontShadowOpacity, c.fontShadowDistance
    if id == "actionbars" or id == "bags" or id == "cooldownManager" then
        outline = BAR_OUTLINE[self.gate and self.own and c[self.key .. "Outline"] or c.fontOutline]
        if self.gate then color = c[prefix .. "Color"] end
    elseif id == "dataTexts" then
        local style = P.Suite.DataTextEffectiveStyle(c, self.bar)
        outline, rendering, shadow = BAR_OUTLINE[style.textOutline], style.fontRendering, style.fontShadow
        self.size, color = style.fontSize, style.valueColor
        opacity, distance = style.fontShadowOpacity, style.fontShadowDistance
    elseif id == "damageMeter" then
        local custom = self.gate and self.own
        local mode = custom and c[prefix .. "Outline"] or c.outline
        outline = METER_OUTLINE[mode]
        rendering = custom and c[prefix .. "Rendering"] or c.rendering
        shadow, opacity, distance = mode == 1 or mode == 5 or mode == 6, c.shadowOpacity, c.shadowDistance
        if prefix == "names" and not c.leftClassColor then color = c.leftColor
        elseif prefix == "values" and not c.rightClassColor then color = c.rightColor
        elseif prefix == "header" then color = c.titleColor
        elseif prefix == "timer" then color = c.timerTextColor end
    elseif id == "minimap" then
        outline, rendering = OUTLINE[c[prefix .. "Outline"]], c[prefix .. "Rendering"]
        shadow, opacity, distance = c[prefix .. "Shadow"], c[prefix .. "ShadowOpacity"], c[prefix .. "ShadowDistance"]
        color = c[prefix .. "Color"]
    elseif id == "chat" then
        if self.bubble then
            color = self.bubble ~= "" and self.own and c["bubbleText" .. self.bubble] or c.bubbleTextColor
            outline, rendering, shadow = "", nil, false
        elseif self.key == "tabFont" then
            color, rendering, shadow = c.tabActiveColor, nil, false
        else
            outline = c.fontOutline ~= 4 and OUTLINE[c.fontOutline] or ""
            shadow = c.fontShadow == 2
        end
    elseif id == "xpBar" then
        outline = XP_OUTLINE[c[prefix .. "Outline"]] or (prefix == "levelText" or prefix == "xpText"
            or prefix == "percentText") and "OUTLINE" or ""
        if self.size == 0 then self.size = prefix == "percentText" and c.displayStyle == 2 and 20 or 11 end
        if c.look == 4 then color = c.separateTextColor and c.customText or c.customBorder end
    elseif id == "battleRes" then outline = "OUTLINE"
    elseif c.fontOutline then
        outline, rendering, shadow, opacity, distance = P.Suite.HUDTextArgs(c)
        color = c.textColor
    elseif prefix ~= "" then
        outline, color = OUTLINE[c[prefix .. "Outline"]], c[prefix .. "Color"]
    end
    self.flags = P.S.FontFlags(outline, rendering)
    self.shadow = shadow == true and rendering ~= P.Suite.FontRendering.SLUG
    self.shadowAlpha, self.distance = (opacity or 100) / 100, distance
    if type(color) == "string" then self.r, self.g, self.b = P.Suite.RGB(color) end
end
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
    local f
    if row.bar and rule.key == row.gate then f = P.DataTextsShellEditors.OwnStyleRow(row.bar)
    else f = P.RuleRow("opt_fonts", row.mod, rule) end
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
        length.min, length.label = 1, Tr("Max name length")
        Field(row, fields, rules.nameEllipsis)
    end
    Field(row, fields, rules.showRealm)
end
local function PlateNames(row, fields)
    local rules = row.spec.rules
    Field(row, fields, rules[row.formatKey])
    if not P.Get(row.mod, row.formatKey) then return end
    Field(row, fields, rules[row.plate .. "NameFormat"])
    if row.limit then Field(row, fields, rules[row.plate .. "NameMaxChars"]) end
end
function Text:fields()
    local fields = {}
    if not P.LoadEditors(true) then return fields end
    if self.names then
        if self.plate then PlateNames(self, fields) else MeterNames(self, fields) end
    end
    for _, rule in ipairs(self.style) do Field(self, fields, rule) end
    return fields
end

local function Label(id, rule)
    local label = Tr(rule.label)
    local section = rule.sectionTitle
    if id == "nameplates" then
        local name = rule.key:match("^friendlyNpc") and "Friendly NPC" or rule.key:match("^friendly") and "Friendly"
            or rule.key:match("^enemy") and "Enemy" or "Neutral"
        local kind = rule.key:match("NameFont$") and "Name" or rule.key:match("CastFont$") and "Castbar" or "Auras"
        return Tr(name) .. "  /  " .. Tr(kind)
    end
    if not section or section == "" or id == "xpBar" then return label end
    return (rule.label == "Font" or rule.label == "Text font") and Tr(section) or label
end
-- Skinning and Tooltips share native Blizzard text settings. Resolving their bindings is the
-- only operation here that needs the skin engine, and happens on an explicit edit.
local Appearance = {}
Appearance.__index, Appearance.guard = Appearance, P.ProfileGuard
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
    if not self.ready then self.caption = Tr("Open settings") return end
    if self.tooltip then
        self.value = card.Setting("unitHealthTextFont") or ""
        self.enabled, self.custom = true, self.value ~= ""
        self.face = self.value
        if self.custom then self.source, self.caption = Tr("Custom font"), nil end
        -- A default face can still have local styling. Match the tooltip's
        -- legacy value switch only while there is no explicit format.
        local mode = card.Setting("unitHealthTextFormat")
        if mode == "" then mode = card.Setting("unitValueText") and "value" or "off" end
        if mode ~= "off" and card.Setting("unitHealth") == "show" then
            local defaults = tips.Defaults.theme.tooltipLayout
            local color = defaults.unitHealthTextColor
            local r, g, b, a = card.UnitBarColor("unitHealthTextColor")
            self.size = card.Setting("unitHealthTextSize")
            self.r, self.g, self.b, self.alpha = r, g, b, a
            self.custom = self.custom or self.size ~= defaults.unitHealthTextSize
                or r ~= color[1] or g ~= color[2] or b ~= color[3] or a ~= color[4]
        end
    else
        self.value = t.GetSelection()
        local status = t.GetStatus()
        self.enabled = skin.DB.enabled == true and skin.DB.blizzardWindowsEnabled ~= false and status.enabled
        self.custom = self.enabled and not status.error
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
        self.dropdown = P.TooltipRows.Card(P.Suite.TooltipAppearance.Engine(), "unitHealthTextFont")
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
    self:prepare()
    return { P.TooltipRows.ColorTarget(P.Suite.Tooltips, "unitHealthTextColor") }
end
local function CanEdit() return not P.Combat() end
function Appearance:fields()
    local fields = {}
    if self.tooltip and self.ready and self.size ~= nil then
        local tips, key = P.Suite.Tooltips, "unitHealthTextSize"
        local card = tips.ItemTooltipCard
        local low, high = card.Range(key)
        fields[1] = {
            id = self.id .. "." .. key, label = Tr("Font size"), kind = "slider",
            min = low, max = high, step = 1, enabled = CanEdit,
            get = function() return card.Setting(key) end,
            set = function(value) return P.TooltipRows.Edit(tips, "Font size", key, value) end,
        }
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
        tooltip = true, label = Tr("Unit health text"), example = "36,420 / 41,800" }, Appearance)
end

local function SharedNameStatus()
    P.ForgetAvailability()
    local kinds = P.Suite.NameplateKinds
    for _, kind in ipairs(kinds.List) do
        local cfg = P.NameplateFonts.Settings(kind)
        if cfg[kinds.Side[kind]] and cfg.look ~= 1 and cfg.look ~= 2 and P.Suite.NameplateText.UsesSharedFont(cfg) then return end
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