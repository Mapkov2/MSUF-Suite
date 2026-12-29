local _, NS = ...
-- Suite.lua owns the order and revision of these module migrations and repairs.
local Steps = {}
NS.SuiteMigrationSteps = Steps
local Catalog = NS.SuiteCatalog

local function Module(modules, id)
    local config = modules[id]
    return type(config) == "table" and config or nil
end

local function EnsureModule(modules, id)
    local config = Module(modules, id)
    if not config then
        config = {}
        modules[id] = config
    end
    return config
end

Steps.EnsureModule = EnsureModule

local function HasSettings(config)
    return config ~= nil and next(config) ~= nil
end

function Steps.ObjectivesTransparent(modules)
    -- The original tracker factory used an opaque card; its exact standard
    -- value moves to the transparent HUD look.
    local objectives = Module(modules, "objectives")
    if objectives and objectives.backgroundOpacity == 82
        and (objectives.colorStyle == nil or objectives.colorStyle == 1) then
        objectives.backgroundOpacity = 0
    end
end

function Steps.HudTypography(modules)
    -- Grow only the previous HUD factory text sizes. Different user choices stay.
    local objectives = Module(modules, "objectives")
    if objectives then
        local title, section = objectives.titleSize, objectives.sectionSize
        if title == nil or title == 16 or title == 17 then objectives.titleSize = 18 end
        if section == nil or section == 10 or section == 16 then objectives.sectionSize = 14 end
        if objectives.entrySize == nil or objectives.entrySize == 13 then objectives.entrySize = 15 end
        if objectives.objectiveSize == nil or objectives.objectiveSize == 11 then objectives.objectiveSize = 13 end
    end
    local announcements = Module(modules, "announcements")
    if announcements and (announcements.subtitleSize == nil or announcements.subtitleSize == 15) then
        announcements.subtitleSize = 16
    end
end

function Steps.ExperienceBarTop(modules)
    -- The former Suite and Forever XP factory positions were at the bottom of
    -- the screen. Move only those known positions to the top center.
    local xp = Module(modules, "xpBar")
    if xp and (xp.point == nil or xp.point == 8)
        and (xp.x == nil or xp.x == 0 or xp.x == 12)
        and (xp.y == nil or xp.y == 148 or xp.y == 1040) then
        xp.point, xp.x, xp.y = 2, 0, -24
    end
end

function Steps.AnnouncementsAnchor(modules)
    -- Older announcement positions were offsets from screen center. Keep them
    -- when new profiles start from the top-center anchor.
    local announcements = Module(modules, "announcements")
    if announcements and announcements.anchor == nil and type(announcements.y) == "number" then
        announcements.anchor = 2
    end
end

function Steps.AnnouncementsFactory(modules)
    -- The first announcements factory showed zones only. It now also replaces
    -- Blizzard's quest, achievement, level and scenario banners.
    local old = Module(modules, "announcements")
    if old and old.eventToasts == nil and old.zone == true
        and old.quests == false and old.achievements == false
        and old.level == false and old.scenario == false
        and old.duration == 4 and old.scale == 100 and old.x == 0 and old.y == -170 then
        old.quests, old.achievements, old.level, old.scenario = true, true, true, true
    end
end

function Steps.DataTextsBagButtons(modules)
    -- An older Retail profile may have DataTexts without a Bag space slot.
    -- Keep Blizzard's bag buttons until that player explicitly chooses this.
    local data = Module(modules, "dataTexts")
    if not data or data.hideBlizzardBagBar ~= nil then return end
    local anySlot = false
    for bar = 1, 3 do
        for slot = 1, 6 do
            local source = data["bar" .. bar .. "Slot" .. slot]
            if source == 3 then return end
            if source ~= nil then anySlot = true end
        end
    end
    if anySlot then data.hideBlizzardBagBar = false end
end

function Steps.BagsBarVisibility(modules)
    local data, bags = Module(modules, "dataTexts"), Module(modules, "bags")
    if not HasSettings(data) or bags and bags.bagBarVisibility ~= nil then return end
    local mode = NS.BagsBarVisibility
    local value = mode.ALWAYS
    if data.enabled ~= false then
        if data.hideBlizzardBagBar ~= false then value = mode.NEVER
        elseif data.bagBarMouseover == true then value = mode.MOUSEOVER end
    end
    EnsureModule(modules, "bags").bagBarVisibility = value
end

function Steps.ActionBarsCustomLook(modules)
    -- Action bar looks are newer than the bars. Existing profiles keep their
    -- exact button colors and spacing and show them as Custom.
    local bars = Module(modules, "actionbars")
    if HasSettings(bars) and bars.look == nil then bars.look = Catalog.actionbars.look.custom end
end

function Steps.BagsCustomLook(modules)
    -- The previous bag appearance was the Forever palette on every client.
    -- Keep it, including missing visual fields in partial saved profiles.
    local bags = Module(modules, "bags")
    if not HasSettings(bags) or bags.look ~= nil then return end
    local look = Catalog.bags.look
    for key, value in pairs(look.presets[3]) do
        if bags[key] == nil then bags[key] = value end
    end
    bags.look = look.custom
end

function Steps.BagsDefaultBorder(modules)
    local bags = Module(modules, "bags")
    -- Start upgraded profiles with the standard frame, including profiles
    -- saved by preview builds that already stored a custom border.
    if bags then bags.backpackBorderStyle = NS.BagsBorderStyle.DEFAULT end
end

function Steps.LookRenumbering(modules)
    -- Preset 2 used to mean Forever and preset 3 meant Custom. Translate the
    -- stored choices before catalog defaults can fill new fields.
    local legacyDefault = NS.Client.isForever and 3 or 1
    for _, id in ipairs({ "chat", "damageMeter" }) do
        local config = Module(modules, id)
        if HasSettings(config) then
            if config.look == nil then
                local custom = false
                for key, value in pairs(Catalog[id].look.presets[legacyDefault]) do
                    if config[key] == nil then
                        config[key] = value
                    elseif config[key] ~= value then
                        custom = true
                    end
                end
                config.look = custom and 4 or legacyDefault
            elseif config.look == 2 then
                config.look = 3
            elseif config.look == 3 then
                config.look = 4
            end
        end
    end
    local data = Module(modules, "dataTexts")
    if HasSettings(data) then
        if data.look == nil then
            data.look = legacyDefault
        elseif data.look == 2 then
            data.look = 3
        end
        for bar = 1, 3 do
            local key = "bar" .. bar .. "Look"
            if data[key] == 2 then
                data[key] = 3
            elseif data[key] == nil and data["bar" .. bar .. "StyleOverride"] then
                data[key] = legacyDefault
            end
        end
    end
    local xp = Module(modules, "xpBar")
    if HasSettings(xp) then
        if xp.look == nil then
            xp.look = legacyDefault
        elseif xp.look == 2 then
            xp.look = 3
        end
    end
end

function Steps.SkyridingColors(modules)
    -- Older Skyriding profiles have a selected look but no editable colors.
    -- Seed only missing fields from that look before defaults apply.
    local sky = Module(modules, "skyriding")
    if not sky then return end
    local presets = Catalog.skyriding.look.presets
    for key, value in pairs(presets[sky.look] or presets[1]) do
        if sky[key] == nil then sky[key] = value end
    end
end

function Steps.ForeverHud(modules)
    -- Forever previously exposed these HUD settings while marking both modules
    -- unavailable. Activate them once now that the runtime is supported.
    EnsureModule(modules, "objectives").enabled = true
    EnsureModule(modules, "announcements").enabled = true
end

function Steps.ForeverActionBars(modules)
    -- Forever profiles normalized with the old disabled default start the bars.
    EnsureModule(modules, "actionbars").enabled = true
end

local PREVIOUS_FOREVER_VISIBILITY = { 1, 1, 4, 1, 4, 6, 6, 6, 6, 6, 1, 1 }
function Steps.ForeverLayout(modules)
    -- Repair the original Forever factory stack without moving bars whose
    -- position or size was customized.
    local data = Module(modules, "dataTexts")
    if data and data.bar1Width == 270 and data.bar1Layout == 1
        and data.bar1Point == 9 and data.bar1X == -20 and data.bar1Y == 20
        and data.bar1Slot1 == 3 and data.bar1Slot2 == 4 and data.bar1Slot3 == 5 then
        data.bar1Width, data.bar1Layout = 340, 2
    end
    local meter = Module(modules, "damageMeter")
    if meter and meter.windowCount == 2
        and meter.w1Width == 260 and meter.w1Height == 170 and meter.w1X == -20 and meter.w1Y == 20
        and meter.w2Width == 260 and meter.w2Height == 170 and meter.w2X == -20 and meter.w2Y == 210 then
        meter.w1Width, meter.w1Y = 340, 60
        meter.w2Width, meter.w2Y = 340, 250
    end
    local bars = Module(modules, "actionbars")
    if not bars or bars.imported ~= false then return end
    local VISIBILITY = NS.ActionBarEnum.VISIBILITY
    for i, visibility in ipairs(PREVIOUS_FOREVER_VISIBILITY) do
        if bars["bar" .. i .. "Visibility"] ~= visibility or bars["bar" .. i .. "ResumeVisibility"]
            ~= (visibility == VISIBILITY.NEVER and VISIBILITY.ALWAYS or visibility) then
            return
        end
    end
    for i = 1, #PREVIOUS_FOREVER_VISIBILITY do
        bars["bar" .. i .. "Visibility"] = VISIBILITY.MOUSEOVER
        bars["bar" .. i .. "ResumeVisibility"] = VISIBILITY.MOUSEOVER
    end
end

function Steps.ForeverPalette(modules)
    local chat = Module(modules, "chat")
    if chat and chat.look == 3 and chat.inputColor == "1a1a1b" then chat.inputColor = "111517" end
    local reminders = Module(modules, "buffReminders")
    if reminders and reminders.borderColor == "e8b855" then reminders.borderColor = "d8b66a" end
    local cooldowns = Module(modules, "cooldownManager")
    if cooldowns then
        for key, color in pairs(cooldowns) do
            if type(key) == "string" and key:sub(-8) == "barColor" and color == "e8b855" then
                cooldowns[key] = "d8b66a"
            end
        end
    end
end

function Steps.BlizzardRaidTracker(modules, db)
    local c = Module(modules, "objectives")
    if c and c.nativeOutsideRaids == nil and c.enabled == false then
        NS.InstallerLayout.UpgradeBlizzardTracker(c, db)
    end
end

function Steps.ObjectivesCollapseState(modules, db)
    -- Collapsed tracker groups used to live inside the settings. They are
    -- runtime state the tracker owns (see S.ModuleState).
    local objectives = Module(modules, "objectives")
    if not objectives then return end
    local groups, entries = objectives.collapsedGroups, objectives.collapsedEntries
    if groups == nil and entries == nil then return end
    objectives.collapsedGroups, objectives.collapsedEntries = nil, nil
    if type(groups) ~= "table" and type(entries) ~= "table" then return end
    db.moduleState = type(db.moduleState) == "table" and db.moduleState or {}
    local state = type(db.moduleState.objectives) == "table" and db.moduleState.objectives or {}
    db.moduleState.objectives = state
    if type(groups) == "table" then state.collapsedGroups = groups end
    if type(entries) == "table" then state.collapsedEntries = entries end
end

function Steps.JundiesNameplateSize(modules)
    -- The first Jundies preset selected Small, shrinking Blizzard's Modern
    -- plate to 75% width. Update only that preset's former size. Editing a
    -- visual setting in the Suite UI switches the look to Custom.
    local plates = Module(modules, "nameplates")
    if plates and plates.look == 1 and plates.nativeStyle == 2 and plates.nativeSize == 2 then
        plates.nativeSize = 3
    end
end

function Steps.JundiesNameplateMarkers(modules)
    -- Early Jundies builds enabled a text star in the middle of the bar.
    -- Custom profiles keep their choice; the preset uses Blizzard's marker.
    local plates = Module(modules, "nameplates")
    if plates and plates.look == 1 then
        plates.enemyEliteMarker, plates.enemyQuestMarker = false, false
    end
end

function Steps.NameplateCastVisibility(modules)
    local plates = Module(modules, "nameplates")
    -- Early profiles styled castbars before the visibility setting existed.
    -- Repair that combination once; explicit Hide and Blizzard look survive.
    if plates and plates.look ~= 2 and plates.enemyCastSkin == true
        and plates.enemyCastDisplay == 2 and plates.enemyCastEnabled == 1 then
        plates.enemyCastEnabled = 2
    end
end

function Steps.JundiesNameplatePalette(modules)
    local plates = Module(modules, "nameplates")
    if not plates or plates.look ~= 1 then return end
    local corrections = {
        enemyTextOutline = { 1, 4 }, friendlyTextOutline = { 1, 4 }, enemyCastOutline = { 1, 4 },
        enemyNeutralColor = { "e5bd45", "e5db00" }, enemyTrivialColor = { "777777", "be301d" },
        enemyThreatLostColor = { "ff4d32", "dd6f00" }, enemyThreatWarningColor = { "ffbd38", "ffe93a" },
        enemyNeutralEnabled = { false, true }, enemyTrivialEnabled = { false, true },
        enemyQuestMarker = { false, true }, enemyQuestOffsetX = { 0, -14 }, enemyQuestOffsetY = { 17, 0 },
        enemyQuestMarkerAnchor = { 1, 5 },
    }
    for key, values in pairs(corrections) do
        if plates[key] == values[1] then plates[key] = values[2] end
    end
end

function Steps.NameplateNativeCastOpacity(modules)
    local plates = Module(modules, "nameplates")
    -- The old preset used a translucent overlay above an opaque native fill.
    -- A replacement fill must be opaque by default. Preserve custom choices.
    if plates and plates.look == 1 and plates.enemyCastFillAlpha == 35 then plates.enemyCastFillAlpha = 100 end
end

-- Buffs, debuffs and crowd control went back to Blizzard's own lists; the
-- fixed DoT slots became the enemy "Dots on target" container. The old
-- tracked row was centred on its Y offset, a container sits on its edge.
local RETIRED_AURA_GROUP_FIELDS = { "Size", "Max", "PerRow", "Rows", "Spacing", "RowSpacing", "Growth", "Filter", "Sort",
    "Reverse", "Allow", "Block", "TimeOverride", "TimeSize", "TimePoint", "TimeX", "TimeY", "StackOverride", "StackSize",
    "StackPoint", "StackX", "StackY" }
function Steps.NameplateAuraContainers(modules)
    local plates = Module(modules, "nameplates")
    if not plates then return end
    local moves = { auraTrackedEnabled = "auraEnemyDotsVisible", auraTrackedSource = "auraEnemyDotsSource",
        auraTrackedIDs = "auraEnemyDotsIDs" .. (NS.Client.isForever and "Forever" or "Retail"),
        auraTrackedMissing = "auraEnemyDotsMissing", auraTrackedAlpha = "auraEnemyDotsMissingAlpha",
        auraTrackedSize = "auraEnemyDotsSize", auraTrackedSpacing = "auraEnemyDotsGap", auraTrackedX = "auraEnemyDotsOffsetX" }
    for old, new in pairs(moves) do
        if plates[old] ~= nil and plates[new] == nil then plates[new] = plates[old] end
        plates[old] = nil
    end
    local y, size = plates.auraTrackedY, plates.auraEnemyDotsSize
    if type(y) == "number" and y == y and plates.auraEnemyDotsOffsetY == nil then
        plates.auraEnemyDotsOffsetY = y - math.floor((type(size) == "number" and size == size and size or 24) / 2)
    end
    plates.auraTrackedY = nil
    for _, group in ipairs({ "buff", "debuff", "control" }) do
        for _, field in ipairs(RETIRED_AURA_GROUP_FIELDS) do plates["aura" .. group .. field] = nil end
    end
end

local TEXT_FIELDS = { "Anchor", "X", "Y", "Size", "Color", "Unknown" }

function Steps.NameplateTypeSettings(modules)
    local plates, X = Module(modules, "nameplates"), NS.NameplateExtensions
    if not plates then return end
    for _, scope in ipairs(X.OpacityScopes) do
        local friendly = scope == "friendly" or scope == "friendlyNpc"
        for _, field in ipairs(X.InteractionFields) do
            local key = scope .. field
            if plates[key] == nil and (not friendly or field:sub(1, 5) ~= "Range") then
                plates[key] = plates["plate" .. field]
            end
        end
        if scope == "friendlyNpc" and plates.friendlyNpcPlateClickThrough == nil then
            plates.friendlyNpcPlateClickThrough = plates.friendlyPlateClickThrough
        end
        for i = 1, 4 do
            local old = "extraText" .. i
            local side = plates[old .. "Side"] or 1
            if side == 1 or side == (friendly and 3 or 2) then
                local key = scope .. "ExtraText" .. i
                if plates[key .. "Source"] == nil then plates[key .. "Source"] = plates[old .. "Source"] end
                for _, field in ipairs(TEXT_FIELDS) do
                    if plates[key .. field] == nil then plates[key .. field] = plates[old .. field] end
                end
            end
        end
    end
end

local function MigrateTextSlots(plates, scope, X)
    for i = 1, 4 do
        local old = scope .. "ExtraText" .. i
        local source = plates[old .. "Source"]
        if X.TextIndicators[source] then
            local key = X.TextKey(scope, source)
            if plates[key] == nil then
                plates[key] = true
                for _, field in ipairs(TEXT_FIELDS) do
                    plates[key .. field] = plates[old .. field]
                end
                plates[key .. "Anchor"] = plates[key .. "Anchor"] or (i == 1 and 1 or 2)
                plates[key .. "Y"] = plates[key .. "Y"] or (i - 1) * -12
            end
        end
        plates[old .. "Source"] = nil
        for _, field in ipairs(TEXT_FIELDS) do plates[old .. field] = nil end
    end
end

function Steps.NameplateTextIndicators(modules)
    local plates, X = Module(modules, "nameplates"), NS.NameplateExtensions
    if not plates then return end
    for _, scope in ipairs(X.OpacityScopes) do
        MigrateTextSlots(plates, scope, X)
        local hostile = scope == "enemy" or scope == "neutral"
        local old = (hostile and "enemy" or "friendly") .. "StatusThreat"
        local key = X.TextKey(scope, 6)
        if plates[old] == true and plates[key] == nil then
            local anchor = NS.AnchorPoints[plates[old .. "Anchor"]] and plates[old .. "Anchor"] or 8
            plates[key] = true
            plates[key .. "Anchor"] = X.TextHealthAnchorStart + anchor
            plates[key .. "X"], plates[key .. "Y"] = plates[old .. "OffsetX"] or 0, plates[old .. "OffsetY"] or -9
            plates[key .. "Color"], plates[key .. "Size"] = plates[old .. "Color"], plates[old .. "Size"] or 11
            plates[key .. "Layer"] = plates[old .. "Layer"]
        end
    end
    for _, side in ipairs({ "enemy", "friendly" }) do
        for _, field in ipairs({ "", "Size", "Anchor", "OffsetX", "OffsetY", "Layer", "Color" }) do
            plates[side .. "StatusThreat" .. field] = nil
        end
    end
    for i = 1, 4 do
        local old = "extraText" .. i
        plates[old .. "Side"] = nil
        plates[old .. "Source"] = nil
        for _, field in ipairs(TEXT_FIELDS) do plates[old .. field] = nil end
    end
end

function Steps.NameplateSkinSwitches(modules)
    local plates = Module(modules, "nameplates")
    if not plates then return end
    if plates.enemy == false then
        if plates.enemySkinEnabled == nil then plates.enemySkinEnabled = false end
        if plates.neutralSkinEnabled == nil then plates.neutralSkinEnabled = false end
    end
    if plates.friendly == false then
        if plates.friendlySkinEnabled == nil then plates.friendlySkinEnabled = false end
        if plates.friendlyNpcSkinEnabled == nil then plates.friendlyNpcSkinEnabled = false end
    end
    plates.enemy, plates.friendly = true, true
end

function Steps.NameplateEnableVisibility(modules)
    local plates = Module(modules, "nameplates")
    if not plates then return end
    if plates.plateEnemies == 3 then plates.enemySkinEnabled, plates.neutralSkinEnabled = false, false end
    if plates.neutralNpcVisible == false then plates.neutralSkinEnabled = false end
    if plates.plateFriendlyPlayers == 3 then plates.friendlySkinEnabled = false end
    if plates.friendlyNPCs == 3 then plates.friendlyNpcSkinEnabled = false end
    plates.plateEnemies, plates.plateFriendlyPlayers, plates.neutralNpcVisible = nil, nil, nil
    if plates.friendlyNPCs ~= 4 then plates.friendlyNPCs = nil end
end

function Steps.NameplateHighlightPatterns(modules)
    local config = Module(modules, "nameplates")
    if not config then return end
    for _, pattern in ipairs(NS.NameplateExtensions.Patterns) do
        local legacy = pattern.kind .. "Pattern"
        for _, suffix in ipairs({ "Texture", "Alpha" }) do
            local value = config[legacy .. suffix]
            if value ~= nil then
                for _, scope in ipairs(NS.NameplateExtensions.OpacityScopes) do
                    local key = scope .. pattern.field .. suffix
                    if config[key] == nil then config[key] = value end
                end
                config[legacy .. suffix] = nil
            end
        end
    end
end

function Steps.NameplateBarsOverride(modules)
    local plates = Module(modules, "nameplates")
    if not plates or plates.barsOverride ~= nil then return end
    local rules = NS.SuiteCatalog.nameplates.rules
    for key, value in pairs(plates) do
        local rule = rules[key]
        -- An old import may name a shared rule whose catalog entry now lives under the Enemy type.
        if not rule and NS.NameplateKinds.BitsOf[key] then rule = rules[NS.NameplateKinds.Key("enemy", key)] end
        if rule and value ~= rule.default and (rule.section == "barGradients" or rule.section == "frameOutline"
            or key == "nativeHealthFillTexture" or key == "nativeHealthBackgroundTexture"
            or key == "hideHealthBarBorders" or key == "enemyBorderSize" or key == "friendlyBorderSize"
            or key == "enemyBorderColor" or key == "friendlyBorderColor" or key == "highlightBorderSize"
            or key == "highlightAggroColor") then
            plates.barsOverride, plates.barsOverrideSaved = true, true
            return
        end
    end
end

function Steps.NameplateOutlineOff(modules)
    local plates = Module(modules, "nameplates")
    if not plates or plates.hideHealthBarBorders ~= true or plates.look == 2 then return end
    plates.enemyOutlineMode, plates.friendlyOutlineMode = 4, 4
    plates.barsOverride, plates.barsOverrideSaved = true, true
    plates.hideHealthBarBorders = false
end

function Steps.FriendlyPlayerDisplay(modules)
    local plates = Module(modules, "nameplates")
    if not plates then return end
    -- The former group-only switch overrode the friendly plate dropdown.
    -- Preserve that visible result before removing the second control.
    if plates.friendlyGroupOnly == true then
        plates.friendlyNamesOnly = 3
    elseif plates.friendlyNamesOnly == 3 then
        plates.friendlyNamesOnly = 4
    end
    plates.friendlyGroupOnly = nil
end

-- The first spec-layout build defaulted to shared positions and had no
-- layouts to restore. Start automatic saving without moving any bar; an
-- explicit shared-layout choice with saved spec layouts remains intact.
function Steps.CooldownSpecLayouts(modules)
    local cooldowns = Module(modules, "cooldownManager")
    if cooldowns and cooldowns.specPositions == false
        and (cooldowns.positionsData == nil or cooldowns.positionsData == "") then
        cooldowns.specPositions = true
    end
end

function Steps.ChatComfort(modules)
    local old = Module(modules, "dailyComfort")
    if not old then return end
    local chat
    for _, key in ipairs({ "chatWheel", "chatClassColors", "noChatFade", "whisperWindows" }) do
        if old[key] ~= nil then
            if not chat then
                chat = EnsureModule(modules, "chatComfort")
            end
            if chat[key] == nil then chat[key] = old[key] end
            old[key] = nil
        end
    end
    if chat and chat.enabled == nil then
        local whisper = chat.whisperWindows
        chat.enabled = old.enabled == true and (chat.chatWheel == true or chat.chatClassColors == true
            or chat.noChatFade == true or whisper == 2 or whisper == 3)
    end
end

function Steps.FloatingXP(modules)
    local combatText = Module(modules, "floatingCombatText")
    if combatText and combatText.showLevelUp == nil then
        -- One setting previously controlled both XP and level-up notices.
        combatText.showLevelUp = combatText.showXP ~= false
        combatText.showXP = false
    end
end

function Steps.RecordModuleLooks(modules, db)
    -- Profiles saved before db.moduleLooks: each module the global look
    -- styles gets the record its settings show (SuiteCatalog.lua
    -- Looks.RecordFor). No module is restyled by this step.
    local records = {}
    for _, id in ipairs(NS.SuiteOrder) do
        local config = Module(modules, id)
        if config and next(config) ~= nil then records[id] = NS.SuiteLooks.RecordFor(id, config, db.globalLook) end
    end
    db.moduleLooks = next(records) and records or nil
end

-- Every plate type got its own copy of each setting it shared with another type (NameplateKinds.lua). A type's
-- own look (the Frame Outline and Textures & Gradient overrides over the shared values) and the separate neutral and
-- friendly NPC health bar sizes fold into its settings first: a type keeps the value it drew with, so no plate
-- changes its look. The shared Bar-look switch becomes the switch of every type that drew with a custom bar look.
local OUTLINE_FIELDS = { "OutlineMode", "BorderEnabled", "NativeBorderEnabled", "BorderSize", "BorderColor", "BorderStyle",
    "OuterFrame", "OuterFrameSize", "OuterFrameColor", "ShadowEnabled", "GlowEnabled", "GlowMode", "GlowColor", "EffectSize" }
local TEXTURE_FIELDS = { "nativeHealthFillTexture", "nativeHealthBackgroundTexture", "healthGradientEnabled",
    "healthGradientStrength", "healthGradientColor", "healthGradientDirLeft", "healthGradientDirRight",
    "healthGradientDirUp", "healthGradientDirDown", "healthGlossEnabled", "healthGlossStrength" }
local STYLE_SWITCHES = { "StyleOutlineOverride", "StyleOutlineOverrideSaved", "StyleTexturesOverride",
    "StyleTexturesOverrideSaved" }
local SIZE_UNITS = { { kind = "neutral", side = "enemy", unit = "neutralNpc" },
    { kind = "friendlyNpc", side = "friendly", unit = "friendlyNpc" } }

local function Capital(text) return (text:gsub("^%l", string.upper)) end

-- Fills `folded` with the value a plate type drew for each field of one own-look group.
local function FoldLook(plates, folded, kind, fields, legacyOf, useOwn)
    local Kinds = NS.NameplateKinds
    for _, field in ipairs(fields) do
        local legacy = legacyOf(Kinds.Side[kind], field)
        local value = plates[legacy]
        local own = plates[kind .. "Style" .. Capital(field)]
        if useOwn and own ~= nil then value = own end
        if value ~= nil then folded[Kinds.Key(kind, legacy)] = value end
    end
end

local function FoldLooks(plates, folded)
    local Kinds = NS.NameplateKinds
    for _, kind in ipairs(Kinds.List) do
        local outline = plates[kind .. "StyleOutlineOverride"] == true
        local textures = plates[kind .. "StyleTexturesOverride"] == true
        FoldLook(plates, folded, kind, OUTLINE_FIELDS, function(side, field) return side .. field end, outline)
        FoldLook(plates, folded, kind, TEXTURE_FIELDS, function(_, field) return field end, textures)
        folded[Kinds.Key(kind, "barsOverride")] = plates.barsOverride == true or outline or textures
        folded[Kinds.Key(kind, "barsOverrideSaved")] = plates.barsOverrideSaved == true
            or plates[kind .. "StyleOutlineOverrideSaved"] == true or plates[kind .. "StyleTexturesOverrideSaved"] == true
    end
    for _, item in ipairs(SIZE_UNITS) do
        local own = plates[item.unit .. "SizeOverride"] == true
        for _, field in ipairs({ "HealthWidthDelta", "HealthHeightDelta" }) do
            local value = plates[item.side .. field]
            if own and plates[item.unit .. field] ~= nil then value = plates[item.unit .. field] end
            folded[item.kind .. field] = value
            -- Friendly NPC reused the old override's key. Only an old-format switch makes this a legacy value.
            if item.kind == item.unit and plates[item.unit .. "SizeOverride"] ~= nil then plates[item.kind .. field] = value end
        end
    end
end

local function RetirePerType(plates)
    local Kinds = NS.NameplateKinds
    for _, kind in ipairs(Kinds.List) do
        for _, switch in ipairs(STYLE_SWITCHES) do plates[kind .. switch] = nil end
        for _, field in ipairs(OUTLINE_FIELDS) do plates[kind .. "Style" .. field] = nil end
        for _, field in ipairs(TEXTURE_FIELDS) do plates[kind .. "Style" .. Capital(field)] = nil end
    end
    for _, item in ipairs(SIZE_UNITS) do
        plates[item.unit .. "SizeOverride"] = nil
        if item.unit == "neutralNpc" then
            plates.neutralNpcHealthWidthDelta, plates.neutralNpcHealthHeightDelta = nil, nil
        end
    end
end

-- Gives each plate type the value a split setting had (a key the profile holds already is kept; folded: values a
-- step worked out for the stored keys) and drops the old key unless a type still stores it under that name.
local function CopyToKinds(plates, legacy, bits, folded)
    local Kinds = NS.NameplateKinds
    local source, kept = plates[legacy], false
    for _, kind in ipairs(Kinds.List) do
        if bits % (Kinds.Bit[kind] * 2) >= Kinds.Bit[kind] then
            local key = Kinds.Key(kind, legacy)
            kept = kept or key == legacy
            -- Only a kept legacy key may be replaced by an active old override. Explicit split destinations win.
            if key == legacy or plates[key] == nil then
                local value = folded and folded[key]
                if value == nil then value = source end
                if value ~= nil then plates[key] = value end
            end
        end
    end
    if not kept then plates[legacy] = nil end
end

local SPLIT_LATER = { highlightAggro = 3, highlightAggroColor = 3, highlightAggroOverride = 3, look = 15 }

function Steps.NameplatePerType(modules)
    local plates, Kinds = Module(modules, "nameplates"), NS.NameplateKinds
    if not plates then return end
    local folded = {}
    FoldLooks(plates, folded)
    -- Replay revision 36 with its original key set, including the then-current master.
    for legacy, bits in pairs(Kinds.BitsOf) do
        if not SPLIT_LATER[legacy] then
            CopyToKinds(plates, legacy, legacy == "enemyTargetMarker" and 3 or bits, folded)
        end
    end
    CopyToKinds(plates, "auraDisplayEnabled", Kinds.ALL, folded)
    RetirePerType(plates)
end

-- The aggro highlight (enemy and neutral plates) and the look preset (every type) got a copy per plate type after
-- the split: each type keeps the value the one setting had.
function Steps.NameplateAggroLook(modules)
    local plates = Module(modules, "nameplates")
    if not plates then return end
    for legacy, bits in pairs(SPLIT_LATER) do CopyToKinds(plates, legacy, bits) end
end

-- "Enable custom aura rows" is gone: a row's own switch turns the row on. A plate type whose master was off keeps
-- its rows off, then the master (stored per type, or as one setting in an old profile) retires.
function Steps.NameplateAuraMaster(modules)
    local plates, Display = Module(modules, "nameplates"), NS.NameplateAuraDisplay
    if not plates then return end
    for _, scope in ipairs(Display.Scopes) do
        local key = NS.NameplateKinds.Key(scope.key, "auraDisplayEnabled")
        local master = plates[key]
        if master == nil then master = plates.auraDisplayEnabled end
        for _, container in ipairs(Display.Containers) do
            local visible = Display.Prefix(scope, container) .. "Visible"
            if master ~= true and plates[visible] ~= nil then plates[visible] = false end
        end
        plates[key] = nil
    end
    plates.auraDisplayEnabled = nil
end

-- Friendly target arrows used the enemy master alongside their own Hide setting. Their new
-- masters start with that effective dependency. Keep the two existing Hide choices independently.
function Steps.NameplateFriendlyArrows(modules)
    local plates = Module(modules, "nameplates")
    if not plates or plates.enemyTargetMarker == nil then return end
    if plates.friendlyTargetMarker == nil then plates.friendlyTargetMarker = plates.enemyTargetMarker end
    if plates.friendlyNpcTargetMarker == nil then plates.friendlyNpcTargetMarker = plates.enemyTargetMarker end
end

function Steps.MinimapLocationChoice(modules)
    -- The location text's source and its zone and subzone switches are one choice now. The fixed sources
    -- Zone and Zone + subzone become the custom source with the same two switches (the same text); Subzone
    -- falls back to the zone, which the custom source does not, so it stays a source of its own.
    local minimap = Module(modules, "minimap")
    local source = minimap and minimap.infoLocationSource
    if source == 2 then
        minimap.infoLocationZone, minimap.infoLocationSubzone = true, false
    elseif source == 5 then
        minimap.infoLocationZone, minimap.infoLocationSubzone = true, true
    else
        return
    end
    minimap.infoLocationSource = 1
end

-- The two old switches gated five page choices. Zero now skips just that trigger.
-- Keep dormant numbers in the profile so migration and export retain every old choice.
local TARGET_PAGES = { Friendly = 1, Hostile = 2 }
local MODIFIER_PAGES = { Shift = 2, Ctrl = 3, Alt = 4 }
local function MigratePageGroup(bars, master, pages)
    local enabled = bars[master]
    for suffix, oldDefault in pairs(pages) do
        local key, saved = "page" .. suffix, "savedPage" .. suffix
        if bars[saved] == nil and (enabled ~= nil or bars[key] ~= nil) then
            local oldPage = bars[key] or oldDefault
            bars[saved] = oldPage
            bars[key] = enabled == true and oldPage or 0
        end
    end
    bars[master] = nil
end
function Steps.ActionBarTriggerPages(modules)
    local bars = Module(modules, "actionbars")
    if not bars then return end
    MigratePageGroup(bars, "pagingTarget", TARGET_PAGES)
    MigratePageGroup(bars, "pagingModifiers", MODIFIER_PAGES)
end

-- Nameplates predating Suite palettes already own their frame colors. Carry
-- the existing choice through an Off/On until the player selects a new look.
function Steps.NameplatePaletteRecord(modules, db)
    local plates = Module(modules, "nameplates")
    if not plates or not NS.SuiteLooks.indexes[db.globalLook] then return end
    local records = NS.SuiteLooks.Records(db)
    if not records.nameplates then records.nameplates = db.globalLook end
end

-- Identify untagged Nexus profiles by palette and layout. Upgrade only untouched controls.
function Steps.NexusHeader(modules, db)
    local xp, map, a = Module(modules, "xpBar"), Module(modules, "minimap"), Module(modules, "playerAuras")
    if not xp or not map or not a or xp.look ~= 4 or xp.customFill ~= "605589" or xp.customPanel ~= "151519" or xp.customBorder ~= "171719"
        or map.borderColor ~= "202024" or a.borderColor ~= "19191a" or type(map.size) ~= "number" or map.size < 120 or map.size > 200 then return end
    NS.InstallerLayout.UpgradeNexusHud(modules)
    if xp.displayStyle == 1 and xp.track == 1 then
        xp.displayStyle, xp.customFill, xp.customPanel, xp.customBorder = 4, "0769bc", "17131e", "121117"
        xp.separateTextColor, xp.showSegments, xp.showSession, xp.showRate, xp.showETA = true, false, false, false, false
        if xp.customRested == "6c8fd6" then xp.customRested = "398d15" end
        if xp.borderSize == 1 then xp.borderSize = 2 end
        if xp.barTexture == "" then xp.barTexture = "Solid" end
        if xp.backgroundTexture == "" then xp.backgroundTexture = "Solid" end
        if xp.xpTextNumbers == 1 then xp.xpTextNumbers = 3 end
        for _, key in ipairs({ "levelTextSize", "xpTextSize", "percentTextSize" }) do if xp[key] == 0 then xp[key] = 11 end end
    end
    if map.infoLocationAnchor == 2 and map.infoLocationY == -4 then
        map.infoLocationY = -1
        if map.infoLocationColor == "ffffff" then map.infoLocationColor = "f4d45a" end
        if type(map.infoLocationWidth) == "number" then map.infoLocationWidth = math.min(map.infoLocationWidth, map.size - 10) end
    end
    if map.infoCoordinatesAnchor == 1 and map.infoCoordinatesX == 4 and map.infoCoordinatesY == -4 then
        map.infoCoordinatesMode, map.infoCoordinatesAnchor, map.infoCoordinatesX, map.infoCoordinatesY = 1, 2, 0, -25
    end
    if map.infoClockAnchor == 8 and map.infoClockY == 9 and map.infoClockSize == 12 and map.infoClockWidth == 120 then
        map.infoClockWidth, map.infoClockY, map.infoClockSize, map.infoClock24Hour = 90, 1, 13, false
    end
    if map.elementSize == 21 then map.elementSize, map.drawerMouseover = 16, true end
    if a.y == -10 and type(a.x) == "number" and math.abs(a.x + map.size * 1.12) <= 1 then
        a.x, a.y = -38, 0
        if a.debuffIconWidth == 32 and a.debuffIconHeight == 32 then a.debuffIconWidth, a.debuffIconHeight = a.iconWidth, a.iconHeight end
    end
    local q, bars = Module(modules, "objectives"), Module(modules, "actionbars")
    if q and q.titleColor == "f6d66b" and q.quickViews then q.quickViews, q.showQuestLevel = false, true end
    if bars and bars.borderColor == "272729" then
        for _, index in ipairs({ 1, 2, 4, 5, 11, 12 }) do bars["bar" .. index .. "Macro"] = false end
    end
    if map.infoWeather or not map.infoFPSAnchor or not map.infoLatencyAnchor then return end
    local state = type(db.moduleState) == "table" and Module(db.moduleState, "minimap")
    local edited = state and Module(state, "edited")
    for key, original in pairs({ infoFPS = false, infoLatency = false, infoStatusColors = true,
        infoFPSAnchor = 7, infoFPSWidth = 100, infoFPSX = 4, infoFPSY = 4, infoFPSSize = 12,
        infoLatencyAnchor = 9, infoLatencyWidth = 110, infoLatencyX = -4, infoLatencyY = 4, infoLatencySize = 12 }) do
        if edited and edited[key] or map[key] ~= nil and map[key] ~= original then return end
    end
    map.infoFPS, map.infoLatency, map.infoStatusColors = true, true, false
    map.infoFPSAnchor, map.infoFPSWidth, map.infoFPSX, map.infoFPSY, map.infoFPSSize = 11, 56, -30, 0, 10
    map.infoLatencyAnchor, map.infoLatencyWidth, map.infoLatencyX, map.infoLatencyY, map.infoLatencySize = 11, 56, 30, 0, 10
end
