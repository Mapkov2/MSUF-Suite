local _, Suite = ...
local P, DB = Suite.SuiteProfiles, Suite.Database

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
-- viewports. Match only the untouched Wayfarer geometry, including attachments.
local function OriginalWayfarerReminders(profile)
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
    if not OriginalWayfarerReminders(base) then
        receipt.wayfarerRemindersRevision = 1
        return false
    end
    if not variants.BeforeMutation(name) then return false end
    local original = OriginalWayfarerReminders(DB.GetProfile(name))
    local ok = original and Suite.Suite.SetMany("buffReminders", {
        point = 3, x = 64, y = -24, size = 24, spacing = 2, columns = 12,
    }) == true or false
    variants.AfterMutation(name)
    if ok or not original then receipt.wayfarerRemindersRevision = 1 end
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
