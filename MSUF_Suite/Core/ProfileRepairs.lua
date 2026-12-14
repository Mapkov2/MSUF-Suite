local _, Suite = ...
local P, DB = Suite.SuiteProfiles, Suite.Database

local LEGACY_TEXTS = { enabled = true, bar1Enabled = true, bar1Point = 8, bar1X = 0,
    bar1Y = 170, bar1Height = 26, bar1Layout = 1, bar1FullScreen = false, bar1Dock = 1, bar1Vertical = false }
local LEGACY_METERS = { enabled = true, windowCount = 2, w1X = 0, w2X = -260,
    w1Y = 0, w2Y = 0, w1Width = 260, w2Width = 260, w1Height = 170, w2Height = 170 }
local LEGACY_MENU = { positionPreset = "custom", layoutMode = "owned", layoutPoint = "BOTTOMRIGHT",
    layoutRelativePoint = "BOTTOMRIGHT", layoutX = -522, layoutY = 0,
    orientation = "vertical", buttonsPerLine = 6, scale = 0.7, spacing = 5, padding = 5,
    buttonSize = 30, iconSize = 22, growth = "LEFT_UP" }

local function Matches(values, expected)
    if not values then return false end
    for key, value in pairs(expected) do
        if values[key] ~= value then return false end
    end
    return true
end

-- Repair only the old installer's complete, untouched paired panel.
-- A moved, resized or disabled group remains the player's choice.
function P.IsLegacyPanel(modules, skinProfile)
    local texts = modules and modules.dataTexts
    local menu = skinProfile and skinProfile.icons and skinProfile.icons.microMenu
    return skinProfile and skinProfile.enabled == true and Matches(texts, LEGACY_TEXTS) and texts.bar1Width == 522
        and Matches(modules.damageMeter, LEGACY_METERS) and Matches(menu, LEGACY_MENU)
end

local function InstalledPreset(receipt, name, layout)
    if not receipt or receipt.status ~= "complete" or receipt.profile ~= layout
        or receipt.frameProfileName ~= name or Suite.InCombat() then return end
    local preset = Suite.DB and Suite.DB.suite and Suite.DB.suite.resetPreset
    if preset and preset.layout == layout then return preset end
end

local function OldPositionChanges(id, preset, old, target)
    local module, state = Suite.DB.suite.modules[id], Suite.Suite.ModuleState(id)
    if not target or not Matches(module, old) or not module.enabled or preset.overrides and preset.overrides[id] == false then return end
    local edited = state and state.edited or {}
    local values = {}
    for key in pairs(old) do
        if edited[key] then return end
        values[key] = target[key]
    end
    return values
end

local function ResetOldPosition(id, preset, old, target)
    local values = OldPositionChanges(id, preset, old, target)
    return not values or Suite.Suite.ResetKeys(id, values) == true
end

local function OldDeckMeter(map, scale)
    return { w1X = -map.size - 48, w1Y = math.floor(100 * scale),
        w1Width = math.max(150, math.floor(222 * scale)), w1Height = math.max(60, math.floor(126 * scale)) }
end

-- SyncActive repairs the menu before EnsureDeckLayout moves an untouched
-- legacy meter. Use the same eligibility check and the same final width.
local function DeckMenuMeter(receipt, meter)
    local preset = Suite.DB.suite.resetPreset
    if receipt.deckLayoutRevision or not preset.width or not preset.height then return meter end
    local targets = Suite.Presets.PageDefaults()
    if not targets.minimap then return meter end
    local old = OldDeckMeter(targets.minimap, Suite.InstallerLayout.CompactScale(preset))
    return OldPositionChanges("damageMeter", preset, old, targets.damageMeter) or meter
end

-- SyncActive owns the skin profile and reactivates it after a successful repair.
function P.RepairCompactMenu(receipt, name, skin)
    local deck = receipt.profile == "deck"
    local revision = deck and "deckMenuRevision" or "centeredMenuRevision"
    if receipt[revision] or not InstalledPreset(receipt, name, receipt.profile) then return false end
    local current = skin.Database.GetProfile(name)
    local menu = current and current.icons and current.icons.microMenu
    local map = Suite.DB.suite.modules.minimap
    if not menu or not map then return false end
    local point = deck and "BOTTOMRIGHT" or "TOPRIGHT"
    local meter = Suite.DB.suite.modules.damageMeter
    local old = menu.layoutY == (deck and 12 or -64) and menu.layoutX == map.x - map.size - 5
        and menu.layoutPoint == point and menu.layoutRelativePoint == point
        and menu.orientation == "vertical" and menu.positionPreset == "custom"
        and (menu.buttonsPerLine == 14 or not Suite.Client.isForever and menu.buttonsPerLine == 13)
    if deck and (not meter or meter.w1X ~= map.x - map.size - 34 or menu.scale ~= 1) then old = false end
    if old then
        local updated = Suite.CopyValue(current)
        if deck then Suite.Presets.FitDeckMenu(updated.icons.microMenu, DeckMenuMeter(receipt, meter))
        else updated.icons.microMenu.layoutY = Suite.InstallerLayout.CenteredMenuY(map) end
        if not skin.Database.SetProfile(name, updated) then return false end
    end
    receipt[revision] = 1
    return old
end

function P.EnsureCenteredTop()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    local preset = InstalledPreset(receipt, name, "centered")
    if not preset or receipt.centeredTopRevision then return false end
    local targets, layout = Suite.Presets.PageDefaults()
    local variants = Suite.ProfileVariants
    if layout ~= "centered" or not targets.minimap or not variants.BeforeMutation(name) then return false end
    local a, r = targets.playerAuras, targets.buffReminders
    local old = { x = -targets.minimap.size - 30, y = -10, iconWidth = 28, iconHeight = 28,
        debuffIconWidth = 32, debuffIconHeight = 32, debuffOffset = 88, debuffX = 0, rowSpacing = 6, spacing = 4 }
    if preset.width then old.perRow = math.max(2, math.min(8, math.floor((preset.width / 2 + old.x - 100) / 32))) end
    local ok = ResetOldPosition("playerAuras", preset, old, a)
        and ResetOldPosition("buffReminders", preset, { point = 3, x = 14, y = -14 }, r)
    variants.AfterMutation(name)
    if ok then receipt.centeredTopRevision = 1 end
    return ok
end

-- Steam Deck originally had no pet layout. Keep filters, custom placements and
-- other frame profiles intact. The host owns the write and overlay refresh.
local function RepairDeckFrames(name, preset, scale)
    local host = Suite.HostBridge
    if host.ActiveFrameProfileName() ~= name then return false end
    local db, fields = host.CurrentFrameProfile(), host.ProfileVariantServices()
    if not fields or not fields.Write or not db or db ~= host.FrameProfile(name) then return false end
    local source = host.FactoryFramePreview("deck")
    if not source or not source.auras3 then return false end
    local fitted = Suite.InstallerLayout.CompactFrames(source, preset)
    local focus, general = db.focus, db.general
    if focus and general and focus.offsetX == fitted.focus.offsetX and focus.offsetY == math.floor(-239 * scale + .5)
        and focus.point == "CENTER" and focus.anchorFrameName == "UIParent" and not general.castbarFocusDetached
        and general.castbarFocusOffsetY == math.floor(18 * scale + .5) then
        fields.Write(db, { "focus", "offsetY" }, fitted.focus.offsetY)
        fields.Write(db, { "general", "castbarFocusOffsetY" }, fitted.general.castbarFocusOffsetY)
    end
    local units = db.auras3 and db.auras3.perUnit
    local pet = units and units.pet
    if units and db.pet and db.pet.offsetX == fitted.pet.offsetX and db.pet.offsetY == fitted.pet.offsetY
        and not (pet and (pet.overrideLayout or pet.overrideSharedLayout
            or pet.layout and next(pet.layout) or pet.layoutShared and next(pet.layoutShared))) then
        for key, value in pairs(fitted.auras3.perUnit.pet) do
            fields.Write(db, { "auras3", "perUnit", "pet", key }, value)
        end
    end
    return true
end

function P.EnsureDeckLayout()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    local preset = InstalledPreset(receipt, name, "deck")
    if not preset or receipt.deckLayoutRevision or not preset.width or not preset.height then return false end
    local targets, layout = Suite.Presets.PageDefaults()
    local variants = Suite.ProfileVariants
    if layout ~= "deck" or not targets.minimap or not variants.BeforeMutation(name) then return false end
    local scale = Suite.InstallerLayout.CompactScale(preset)
    local x = -math.max(258, math.floor(238 * scale) + 30)
    local old = { x = x, y = -10, iconWidth = 28, iconHeight = 28, debuffIconWidth = 32, debuffIconHeight = 32,
        debuffOffset = 88, debuffX = 0, rowSpacing = 6, spacing = 4,
        perRow = math.max(2, math.min(8, math.floor((preset.width / 2 + x - 100) / 32))) }
    local meter = OldDeckMeter(targets.minimap, scale)
    local ok = ResetOldPosition("playerAuras", preset, old, targets.playerAuras)
        and ResetOldPosition("buffReminders", preset, { point = 3, x = 14, y = -14 }, targets.buffReminders)
        and ResetOldPosition("damageMeter", preset, meter, targets.damageMeter)
        and (receipt.keepFrames or RepairDeckFrames(name, preset, scale))
    variants.AfterMutation(name)
    if ok then receipt.deckLayoutRevision = 1 end
    return ok
end

-- Preserve edits to the old tracker, including the player's group order.
local OLD_TRACKER = { sectionSize = 16, entrySize = 13, mutedColor = "c3c1b5", dividerColor = "b69a36" }
local GROUPING = { groupQuestsByHeader = true, questCurrentZoneFirst = true, questZoneSort = true }
local function NexusTrackerChanges(c)
    local changes, rules = {}, Suite.SuiteCatalog.objectives.rules
    local state = Suite.Suite.ModuleState("objectives")
    local edited = state and type(state.edited) == "table" and state.edited or {}
    local customOrder = c.groupQuestsByZone or c.groupQuestsByHeader or c.questZoneSort ~= 1
        or c.questZoneOrder ~= "" or edited.groupQuestsByHeader or edited.questZoneSort or edited.questCurrentZoneFirst
    for key, value in pairs(Suite.InstallerLayout.NexusTracker) do
        local old = OLD_TRACKER[key] or rules[key].default
        if not edited[key] and c[key] == old and not (customOrder and GROUPING[key]) then changes[key] = value end
    end
    return changes
end

function P.EnsureNexusTracker()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if not receipt or receipt.status ~= "complete" or receipt.profile ~= "nexus" or receipt.keepFrames
        or receipt.nexusTrackerRevision or receipt.frameProfileName ~= name or Suite.InCombat() then return false end
    local db = Suite.DB and Suite.DB.suite
    if not db or not db.modules or db.resetPreset and db.resetPreset.layout ~= "nexus" then return false end
    local variants = Suite.ProfileVariants
    if not variants.BeforeMutation(name) then return false end
    local tracker = db.modules.objectives
    local changes = tracker and NexusTrackerChanges(tracker)
    local ok = changes and next(changes) and Suite.Suite.SetMany("objectives", changes) == true or false
    variants.AfterMutation(name)
    if ok or changes and not next(changes) then receipt.nexusTrackerRevision = 1 end
    return ok
end

-- The first Nexus used the same frame-relative center for HP and power.
-- Only change unedited embedded slots. Detached player text has its own bar.
local function NexusCenterCollision(row, key)
    return type(row) == "table" and row.directTextLayout and row.showHP ~= false and row.showPowerText ~= false
        and row.showPowerBar ~= false and not row.powerBarDetached and row.embedPowerBarIntoHealth ~= false
        and type(row.powerBarHeight) == "number" and row.powerBarHeight > 0 and row.powerBarHeight <= 7
        and (row.textCenter == "CURPERCENT" or key == "pet" and row.textCenter == "PERCENT"
            and type(row.width) == "number" and type(row.hpTextCenterFontSize) == "number" and row.width < 7 * row.hpTextCenterFontSize)
        and row.hpTextSeparator == " | " and row.powerTextCenter == "CURRENT"
        and (not row.powerTextLeft or row.powerTextLeft == "NONE") and row.powerTextRight == "NONE"
        and row.directHealthCenterPoint == "CENTER" and row.directHealthCenterRelativePoint == "CENTER"
        and row.directHealthCenterOffsetX == 0 and row.directHealthCenterOffsetY == 0
        and row.directPowerCenterPoint == "CENTER" and row.directPowerCenterRelativePoint == "CENTER"
        and row.directPowerCenterOffsetX == 0 and row.directPowerCenterOffsetY == 0
end

function P.EnsureNexusUnitText()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if not receipt or receipt.status ~= "complete" or receipt.profile ~= "nexus" or receipt.keepFrames
        or receipt.nexusUnitTextRevision or receipt.frameProfileName ~= name or Suite.InCombat() then return false end
    local host, variants = Suite.HostBridge, Suite.ProfileVariants
    if host.ActiveFrameProfileName() ~= name or not variants.Register() then return false end
    local fields = host.ProfileVariantServices()
    local db = host.CurrentFrameProfile()
    if not fields or not fields.Write or not db or db ~= host.FrameProfile(name) then return false end
    if not variants.BeforeMutation(name) then return false end
    local changed = false
    for _, key in ipairs({ "target", "focus", "boss", "pet" }) do
        local row = db[key]
        if NexusCenterCollision(row, key) then
            fields.Write(db, { key, "powerTextCenter" }, "NONE")
            fields.Write(db, { key, "showPowerText" }, false)
            fields.Write(db, { key, "directHealthCenterOffsetY" }, math.ceil(row.powerBarHeight / 2))
            local originalHeight = key == "target" and 46 or key == "focus" and 40 or key == "boss" and 41
            if originalHeight and row.levelIndicatorAnchor == "TOPLEFT" and row.levelIndicatorOffsetX == 6
                and type(row.height) == "number" and type(row.levelIndicatorSize) == "number"
                and row.levelIndicatorOffsetY == math.floor(8 * row.height / originalHeight + .5) then
                fields.Write(db, { key, "levelIndicatorOffsetX" }, 12)
                fields.Write(db, { key, "levelIndicatorOffsetY" }, math.max(row.levelIndicatorOffsetY + 2, math.ceil(row.levelIndicatorSize / 2) + 2))
            end
            changed = true
        end
    end
    variants.AfterMutation(name)
    receipt.nexusUnitTextRevision = 1
    return changed
end

-- Update only the original tooltip settings of the installed Modern Dark
-- profile. Personal anchors and every other profile keep their positions.
local function OriginalModernDarkTooltip(profile)
    local modules = profile and profile.suite and profile.suite.modules
    local config, meter = modules and modules.tooltipDetails, modules and modules.damageMeter
    if not config or config.growth ~= 1 or not meter or meter.w1Y ~= 32 or meter.w1Height ~= 250 or not meter.headerOutside then return false end
    if (config.uiElementAnchor or 1) > 1 or (config.unitFrameAnchor or 1) > 1
        or (config.worldUnitAnchor or 1) > 1 or (config.worldObjectAnchor or 1) > 1 then return false end
    return config.enabled == false and config.anchor == 1 and config.fixedX == -24 and config.fixedY == 24
        or config.enabled == true and config.anchor == 3 and config.fixedX == -12 and config.fixedY == 340
end
function P.EnsureModernDarkTooltips()
    local installation = Suite.RootDB and Suite.RootDB.installation
    local name = DB.GetActiveProfileName()
    if Suite.InCombat() or not installation or installation.status ~= "complete" or installation.profile ~= "modernDark"
        or installation.frameProfileName ~= name or installation.modernDarkTooltipRevision == 2 then return false end
    local base = Suite.ProfileVariants.BaseProfile(name)
    if not base then return false end
    if not OriginalModernDarkTooltip(base) then
        installation.modernDarkTooltipRevision = 2
        return false
    end
    if not Suite.ProfileVariants.BeforeMutation(name) then return false end
    local original = OriginalModernDarkTooltip(DB.GetProfile(name))
    local ok = original and Suite.Suite.SetMany("tooltipDetails", {
        enabled = true, anchor = 1, growth = 1, fixedX = -12, fixedY = 340,
        worldUnitAnchor = 4, worldUnitX = -12, worldUnitY = 340, worldObjectAnchor = 4, worldObjectX = -12, worldObjectY = 340,
    }) == true or false
    Suite.ProfileVariants.AfterMutation(name)
    if ok or not original then installation.modernDarkTooltipRevision = 2 end
    return ok
end
local function OriginalModernDarkPetBar(profile)
    local modules = profile and profile.suite and profile.suite.modules
    local bar = modules and modules.actionbars
    return bar and bar.enabled ~= false and bar.bar4Y == 130 and bar.bar12Point == 8
        and bar.bar12X == 240 and bar.bar12Y == 170 and bar.bar12Size == 30 and bar.bar12Rows == 1
        and bar.bar12Visibility == Suite.ActionBarEnum.VISIBILITY.NEVER
end

function P.EnsureModernDarkPetBar()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if Suite.InCombat() or not receipt or receipt.status ~= "complete" or receipt.profile ~= "modernDark"
        or receipt.frameProfileName ~= name or receipt.modernDarkPetBarRevision == 1 then return false end
    local base = Suite.ProfileVariants.BaseProfile(name)
    if not base then return false end
    if not OriginalModernDarkPetBar(base) then
        receipt.modernDarkPetBarRevision = 1
        return false
    end
    if not Suite.ProfileVariants.BeforeMutation(name) then return false end
    local original = OriginalModernDarkPetBar(DB.GetProfile(name))
    local ok = original and Suite.Suite.SetMany("actionbars", {
        bar12X = 0, bar12Y = 92, bar12Visibility = Suite.ActionBarEnum.VISIBILITY.ALWAYS,
    }) == true or false
    Suite.ProfileVariants.AfterMutation(name)
    if ok or not original then receipt.modernDarkPetBarRevision = 1 end
    return ok
end

-- The old center +581 offset put the icons above the screen on shorter
-- viewports. Match only the untouched geometry, including attachments.
local function OriginalHighReminders(profile)
    local modules = profile and profile.suite and profile.suite.modules
    local c = modules and modules.buffReminders
    return c and c.point == 1 and c.x == 0 and c.y == 581 and c.size == 72
        and c.spacing == 12 and c.columns == 8 and c.anchorTarget == "" and not c.followCursor
end

function P.EnsureWayfarerBuffReminders()
    local receipt = Suite.RootDB and Suite.RootDB.installation
    if not receipt or receipt.profile ~= "wayfarer" or receipt.status ~= "complete"
        or receipt.wayfarerRemindersRevision == 1 or Suite.InCombat() then return false end
    local name, variants = DB.GetActiveProfileName(), Suite.ProfileVariants
    if receipt.frameProfileName ~= name then return false end
    local base = variants.BaseProfile(name)
    if not base then return false end
    if not OriginalHighReminders(base) then
        receipt.wayfarerRemindersRevision = 1
        return false
    end
    if not variants.BeforeMutation(name) then return false end
    local original = OriginalHighReminders(DB.GetProfile(name))
    local ok = original and Suite.Suite.SetMany("buffReminders", {
        point = 3, x = 64, y = -24, size = 24, spacing = 2, columns = 12,
    }) == true or false
    variants.AfterMutation(name)
    if ok or not original then receipt.wayfarerRemindersRevision = 1 end
    return ok
end

-- Nexus used the same off-screen geometry as the early Wayfarer preset.
-- Read the fitted preset just once and only copy fields still at their old values.
local OLD_NEXUS_REMINDERS = {
    enabled = false, point = 1, x = 0, y = 581, size = 72, spacing = 12, columns = 8, countSize = 12,
    classReminders = false, groupBuff = false, onlyInRange = false, personalBuffWarningSeconds = 0,
    remindBeforeMinutes = 14, consumable_showWorld = true, foreverWellFed = false, foreverWeaponImbues = false,
    healthstoneFromWarlock = true, readyCheckMana = true, borderColor = "333333",
    class_glow = 1, class_glowColor = "ffd200", consumable_glow = 1, consumable_glowColor = "ffd200",
}
local function NexusReminderChanges(c, defaults, edited)
    local changes = {}
    for key, old in pairs(OLD_NEXUS_REMINDERS) do
        if not edited[key] and c[key] == old and defaults[key] ~= old then changes[key] = defaults[key] end
    end
    return changes
end

function P.EnsureNexusBuffReminders()
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if not receipt or receipt.status ~= "complete" or receipt.profile ~= "nexus" or receipt.keepFrames
        or receipt.nexusRemindersRevision or receipt.frameProfileName ~= name or Suite.InCombat() then return false end
    local preset = Suite.DB and Suite.DB.suite and Suite.DB.suite.resetPreset
    if type(preset) ~= "table" or preset.layout ~= "nexus" then return false end
    local variants, state = Suite.ProfileVariants, Suite.Suite.ModuleState("buffReminders")
    local edited = state and type(state.edited) == "table" and state.edited or {}
    if edited.enabled or type(receipt.moduleOverrides) == "table" and receipt.moduleOverrides.buffReminders == false
        or type(preset.overrides) == "table" and preset.overrides.buffReminders == false
        or not OriginalHighReminders(variants.BaseProfile(name)) then
        receipt.nexusRemindersRevision = 1
        return false
    end
    local defaults, layout = Suite.Presets.PageDefaults()
    if layout ~= "nexus" or not defaults.buffReminders or not variants.BeforeMutation(name) then return false end
    local m = Suite.DB.suite.modules
    local changes = NexusReminderChanges(m.buffReminders, defaults.buffReminders, edited)
    local ok = not next(changes) or Suite.Suite.SetMany("buffReminders", changes) == true
    local q, target = m.questProgress, defaults.questProgress
    local notes = Suite.Suite.ModuleState("questProgress")
    local moved = notes and type(notes.edited) == "table" and notes.edited.y
    if ok and not moved and q and target and q.y == -40 and q.x == target.x and q.width == target.width
        and q.cardStyle == 2 and target.y < q.y then
        ok = Suite.Suite.SetMany("questProgress", { y = target.y }) == true
    end
    variants.AfterMutation(name)
    if ok then receipt.nexusRemindersRevision = 1 end
    return ok
end

local function OriginalPreMidnightHUDVisibility(profile, scope)
    local modules = profile and profile.suite and profile.suite.modules
    local hud = modules and modules.hudVisibility
    return hud and hud.enabled == true and hud[scope] == true and hud.mode == 3
        and hud.opacity == 25 and hud.delay == 2 and hud.worldOnly == true and hud.onTaxi == false
        and hud.hover == true and hud.actionBars == true and hud.procAlerts == false
        and (scope ~= "cooldownManager" or hud.dataTexts == true)
end

local function RepairPreMidnightHUDVisibility(scope, revision)
    local receipt, name = Suite.RootDB and Suite.RootDB.installation, DB.GetActiveProfileName()
    if Suite.InCombat() or not receipt or receipt.status ~= "complete"
        or receipt.profile ~= "preMidnight" or receipt.frameProfileName ~= name
        or receipt[revision] == 1 then return false end
    local variants = Suite.ProfileVariants
    local base = variants.BaseProfile(name)
    if not base then return false end
    if not OriginalPreMidnightHUDVisibility(base, scope) then
        receipt[revision] = 1
        return false
    end
    if not variants.BeforeMutation(name) then return false end
    local original = OriginalPreMidnightHUDVisibility(DB.GetProfile(name), scope)
    local ok = original and Suite.Suite.Set("hudVisibility", scope, false) == true or false
    variants.AfterMutation(name)
    if ok or not original then receipt[revision] = 1 end
    return ok
end

function P.EnsurePreMidnightCooldownVisibility()
    if not Suite.Client.isForever then return false end
    return RepairPreMidnightHUDVisibility("cooldownManager", "preMidnightCooldownVisibilityRevision")
end

function P.EnsurePreMidnightDataTextVisibility()
    return RepairPreMidnightHUDVisibility("dataTexts", "preMidnightDataTextVisibilityRevision")
end
