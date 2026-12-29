"""Nexus preset discovery, normalized installer geometry and Core import on both clients."""
import subprocess
import sys
from pathlib import Path

from suite_factory_profile_smoke import LUA, lua_literal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_nexus_factory as nexus
from build_forever_factory_preview import decode
from build_modern_dark_factory import literal, PRESETS


CHECK = r"""
local root, host = arg[1], arg[2]
local fixtures = FIXTURES
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local Copy
local installed = {}
local function CheckUnitText(db)
    local player = db.player
    assert(player.powerBarDetached and player.detachedPowerBarTextOnBar and player.showPowerText)
    assert(player.powerTextCenter == "CURRENT" and player.directHealthCenterOffsetY == 0)
    for _, key in ipairs({"target", "focus", "boss", "pet"}) do
        local u = db[key]
        assert(u.showPowerBar and u.embedPowerBarIntoHealth and not u.powerBarDetached)
        assert(not u.showPowerText and u.powerTextCenter == "NONE", key .. " power overlaps health")
        assert(u.directHealthCenterRelativePoint == "CENTER")
        assert(math.abs(2*u.directHealthCenterOffsetY - u.powerBarHeight) <= 1, key .. " HP off center")
        assert(u.height - u.powerBarHeight >= u.hpTextCenterFontSize + 2, key .. " HP overlaps power strip")
        if key ~= "pet" then
            assert(u.textCenter == "CURPERCENT")
            assert(u.levelIndicatorOffsetX >= u.levelIndicatorSize * .9, key .. " level outside frame")
            assert(u.levelIndicatorOffsetY >= u.levelIndicatorSize / 2 + 1, key .. " level overlaps HP")
            if key == "target" then assert(u.width >= 10 * u.hpTextCenterFontSize + 4, key .. " long health value") end
        end
    end
    for _, key in ipairs({"pet", "targettarget"}) do
        local u = db[key]
        -- The two compact fixtures are 48 and 61 units wide.
        local mode = u.width <= 61 and "PERCENT" or "CURPERCENT"
        assert(u.textCenter == mode, key .. " health text does not fit the side frame")
    end
end
local function CheckGroups(db, width, height, fitted)
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local g = db[key]
        local count = key == "gf_party" and 5 or key == "gf_raid" and 40 or 20
        local cols = math.ceil(count / g.unitsPerColumn)
        local w = (g.width + g.spacing) * cols - g.spacing
        local h = (g.height + g.spacing) * g.unitsPerColumn - g.spacing
        assert(cols <= g.maxColumns and g.offsetX + w < width / 2, key .. " too wide")
        assert(height / 2 - g.offsetY - h / 2 > 32 and height / 2 - g.offsetY + h / 2 < height * .78, key .. " overlaps chat")
        assert(g.nameMaxChars > 0 and g.fontStyle.nameMaxChars and g.nameShortenEnabled, key .. " has no name limit")
        assert(g.roleIconStyle == "MSUF_ROLES" and g.roleIconShowTank and g.roleIconShowHealer and not g.roleIconShowDPS)
        if fitted then
            assert(g.roleIconAnchor == "TOPLEFT" and g.leaderIconAnchor == "TOPRIGHT")
            assert(g.nameOffsetX > g.roleIconSize and g.nameRightInset > g.leaderIconSize)
            assert(g.nameOffsetX + g.nameMaxChars * g.nameFontSize * .8 < g.width - g.nameRightInset)
            local edge = 0
            for _, name in ipairs({ "debuff", "externals", "buff" }) do
                local lane = g.auras[name]
                assert(lane.anchor == "BOTTOMLEFT" and lane.x > edge and lane.y > g.powerHeight, key .. " " .. name)
                edge = lane.x + (lane.size + lane.spacing) * lane.max - lane.spacing
            end
            assert(g.raidMarkerAnchor == "BOTTOMRIGHT" and edge < g.width + g.raidMarkerX - g.raidMarkerSize)
            assert(g.statusTextAnchor == "TOP" and g.statusOffsetY == -1)
        else
            -- The original unscaled export is also imported directly below.
            local right = g.width + g.raidMarkerX - g.raidMarkerSize
            assert(g.nameOffsetX + g.nameMaxChars * g.nameFontSize < right, key .. " name meets marker")
            assert(g.raidMarkerX < g.leaderIconX - g.leaderIconSize)
            local edge = g.roleIconX + g.roleIconSize
            local top = g.roleIconY + g.roleIconSize
            for _, name in ipairs({ "externals", "debuff", "buff" }) do
                local lane = g.auras[name]
                assert(lane.anchor == "BOTTOMLEFT" and lane.x > edge and lane.y > g.powerHeight, key .. " " .. name)
                edge = lane.x + lane.size
                top = math.max(top, lane.y + lane.size)
            end
            assert(edge + (g.showGroupNumber and 20 or 2) <= g.width)
            assert(top < g.height / 2 + g.readyCheckY - g.readyCheckSize / 2)
            assert(g.readyCheckY + g.readyCheckSize / 2 < g.height / 2 - g.nameFontSize - 2)
            assert(g.statusOffsetY == g.readyCheckY and g.readyCheckX - g.readyCheckSize / 2 > g.width * .25)
        end
    end
end
local function CheckTracker(c)
    assert(c.illustratedGroupHeadings and c.groupUnderlines and c.compactQuestRows)
    assert(c.groupQuestsByHeader and c.questCurrentZoneFirst and c.questZoneSort == 2 and not c.groupQuestsByZone)
    assert(c.groupReadyQuests and c.completeGroupColor == c.completeColor and c.completeColor == "83d896")
    assert(c.questProgressColumn and c.showQuestObjectiveIcons and c.backgroundOpacity > 0)
    assert(c.sectionSize > c.entrySize and c.entrySize > c.objectiveSize)
end
local function CheckReminders(c, forever)
    assert(c and c.enabled and c.classBuff and c.classReminders and c.groupBuff, "Nexus buff reminders are off")
    assert(c.onlyInRange and not c.instancesOnly and c.showWorld and c.class_showWorld and not c.consumable_showWorld)
    assert(c.consumable_showRaidMythic and c.consumable_showDungeonNormal and c.showMythicPlus)
    assert(c.personalBuffWarningSeconds == 30 and c.remindBeforeMinutes == 3)
    assert(c.point == 3 and c.x == 12 and c.y == -36 and c.columns == 12 and c.anchorTarget == "" and not c.followCursor)
    assert(c.size >= 22 and c.size <= 32 and c.spacing >= 3 and c.spacing <= 6)
    assert(c.iconSkin == "CUSTOM" and c.iconShape == 1 and c.borderColor == "272729" and c.reminderSound == 1)
    assert(c.class_glow == 3 and c.class_glowColor == "8bb8df" and c.consumable_glow == 3 and c.consumable_glowColor == "f6d66b")
    assert(not c.raidBuffOverview and not c.healthstoneFromWarlock and not c.readyCheckMana)
    if forever then
        assert(c.classInnerFire and c.classMageArmor and c.foreverWellFed and c.foreverWeaponImbues)
    else
        assert(c.autoFood and c.autoFlask and c.autoRoguePoisons and c.autoWeapon)
    end
end
local function CheckHUD(m, forever, width)
    local b, q, xp, p = m.announcements, m.questProgress, m.xpBar, m.nameplates
    assert(b.enabled and b.zone and b.anchor == 1 and not b.levelClean and not b.showBoxArt)
    assert(b.zoneColor == m.objectives.titleColor and b.frameStyle == 2 and b.colorStyle == 2)
    assert(q.enabled and q.replaceBlizzard and q.cardStyle == 2 and q.showCount and q.showQuestTitle)
    assert(q.backgroundColor == xp.customPanel and q.questTitleColor == b.zoneColor and q.showBar and q.showBorder)
    local top = -b.y * b.scale / 100
    assert(top >= -xp.y + xp.height + 6, "zone banner touches XP")
    local left, right = (q.x - q.width/2) * q.scale/100, (q.x + q.width/2) * q.scale/100
    assert(left >= -width/2 and right <= width/2)
    assert(-q.y * q.scale/100 >= top + 130 * b.scale/100 + 5 or right < -math.max(xp.width/2, 330*b.scale/100),
        "quest notices touch announcement")
    assert(p.enabled and p.enemyTextMode == 4 and p.nativeStyle == 5 and p.targetScalePercent == 112)
    for _, k in ipairs({"enemy","neutral"}) do
        assert(p[k.."QuestOffsetX"] >= p[k.."QuestMarkerSize"]/2+2, "quest icon enters the name")
        assert(p[k.."SkinEnabled"] and p[k.."Look"] == 3 and p[k.."BarsOverride"])
        assert(p[k.."QuestMarker"] and p[k.."QuestMarkerAnchor"] == 4 and p[k.."QuestOffsetY"] >= p[k.."QuestMarkerSize"]/2)
        assert(p[k.."RaidRelativeAnchor"] == 5 and p[k.."RaidIconOffsetX"] + p[k.."RaidIconSize"]/2 < p[k.."ExtraTextThreatX"] - 20)
        assert(p[k.."TargetMarker"] and p[k.."TargetStyle"] == 1 and p[k.."TargetLayout"] == 2)
        assert(p[k.."TargetColor"] == "ffffff" and p[k.."RoleColors"] and p[k.."TankMode"] and not p[k.."UnitFrameColors"])
        assert(p[k.."HealthTextOffsetY"] == (forever and 0 or -18))
        assert(p[k.."LevelEnabled"] and p[k.."LevelAnchor"] == 2 and p[k.."CenterName"])
        assert(p[k.."ExtraTextThreat"] and p[k.."ExtraTextThreatAnchor"] == 3 and not p[k.."ExtraTextThreatUnknown"])
    end
end
for _, forever in ipairs({ false, true }) do
    _G.MapkoSkin = nil
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1280, uiHeight = 720,
        addons = { MSUF_Suite_Skin = true } })
    installed[forever] = Suite
    Copy = Suite.CopyValue
    local skin = H.FakeSkin()
    skin.ProfileIO.PrepareProfile = function(text)
        assert(text == Suite.NexusSkinCompact)
        return Copy(assert(fixtures[text]).payload)
    end
    local decode = MSUF_TryDecodeCompactString
    MSUF_TryDecodeCompactString = function(text)
        if fixtures[text] then return Copy(fixtures[text]) end
        return decode(text)
    end
    local encode = MSUF_EncodeCompactTable
    MSUF_EncodeCompactTable = function(data, prefix)
        if data.kind ~= "all" then return encode(data, prefix) end
        assert(prefix == "MSUF3")
        local key = data.profile == "Portrait Focused Glow" and "MSUF3:glow"
            or data.profile == "Cinematic" and "MSUF3:cinematic" or "MSUF3:fit"
        fixtures[key] = Copy(data)
        return key
    end
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local previous, offered = MSUF_DB
    for _, preset in ipairs(Suite.API.GetSetupFramePresets()) do
        if preset.name == "Nexus" then offered = preset.compact end
    end
    assert(offered == "MSUF3:fit" and fixtures[offered].payload.player.width == 121, "Core picker did not fit Nexus")
    local frames = assert(Suite.HostBridge.FactoryFramePreview("nexus"))
    local profile = assert(Suite.ProfileIO.PrepareProfile(Suite.NexusModuleCompact, false))
    local modules = profile.suite.modules
    CheckReminders(modules.buffReminders, forever)
    assert(modules.actionbars.bar1Size == 40 and modules.actionbars.bar1Spacing == 6)
    assert(modules.actionbars.bar2Visibility == 1 and modules.actionbars.bar3Visibility == 6)
    assert(modules.cooldownManager.ess_perRow == 6 and modules.cooldownManager.uti_perRow == 7)
    assert(modules.cooldownManager.uti_maxIcons == 14 and modules.cooldownManager.buf_size == 32)
    assert(modules.minimap.shape == 1 and modules.minimap.size == 200 and modules.damageMeter.windowCount == 1)
    assert(modules.chat.windowWidth == 479 and modules.objectives.enabled and modules.xpBar.enabled)
    local xp = modules.xpBar
    assert(xp.displayStyle == 4 and xp.hideBlizzard and xp.hideBlizzardTracking, "Nexus native XP suppression or layout missing")
    assert(xp.separateTextColor and xp.customText == "ffffff" and not (xp.showRate or xp.showSession or xp.showETA or xp.showSegments))
    assert(modules.minimap.infoCoordinatesMode == 1 and modules.minimap.infoCoordinatesY <= modules.minimap.infoLocationY - 20)
    assert(modules.minimap.infoFPS and modules.minimap.infoLatency and not modules.objectives.quickViews)
    -- Upgrade a fitted profile at its old revision, including the 183-unit map.
    local function Legacy()
        local db = Copy(profile.suite)
        -- Revision 43 introduced NexusHeader. Later migrations must not move this fixture.
        db.revision = 42
        local m = db.modules
        local xp, map, a = m.xpBar, m.minimap, m.playerAuras
        xp.customFill, xp.customBorder, xp.customPanel, xp.customRested = "605589", "171719", "151519", "6c8fd6"
        xp.displayStyle, xp.width, xp.separateTextColor, xp.hideBlizzardTracking, xp.borderSize = 1, 457, false, false, 1
        xp.showSession, xp.showRate, xp.showETA, xp.showSegments, xp.xpTextNumbers = true, true, true, true, 1
        xp.barTexture, xp.backgroundTexture = "", ""
        xp.levelTextSize, xp.xpTextSize, xp.percentTextSize = 0, 0, 0
        map.size, map.infoLocationWidth, map.infoLocationColor, map.infoLocationY = 183, 170, "ffffff", -4
        map.infoCoordinatesMode, map.infoCoordinatesAnchor, map.infoCoordinatesX, map.infoCoordinatesY = 2, 1, 4, -4
        map.infoClockWidth, map.infoClockY, map.infoClockSize, map.infoClock24Hour = 120, 9, 12, true
        map.elementSize, map.drawerMouseover, map.infoStatusColors = 21, false, true
        map.infoFPS, map.infoLatency = false, false
        map.infoFPSAnchor, map.infoFPSWidth, map.infoFPSX, map.infoFPSY, map.infoFPSSize = 7, 100, 4, 4, 12
        map.infoLatencyAnchor, map.infoLatencyWidth, map.infoLatencyX, map.infoLatencyY, map.infoLatencySize = 9, 110, -4, 4, 12
        a.x, a.y, a.iconWidth, a.iconHeight = -205, -10, 29, 29
        m.objectives.quickViews, m.objectives.showQuestLevel, m.objectives.y = true, false, -250
        m.actionbars.bar1Macro, m.questProgress.enabled = true, false
        return db, m
    end
    local old, upgraded = Legacy()
    Suite.Suite.Migrate(old)
    assert(old.revision == Suite.Suite.MigrationRevision)
    for _, key in ipairs({"xpBar", "minimap", "playerAuras", "objectives", "actionbars"}) do
        for field, value in pairs(upgraded[key]) do
            local ref = modules[key][field]
            if type(value) ~= "table" and field ~= "width" and field ~= "size" and field ~= "infoLocationWidth"
                and field ~= "iconWidth" and field ~= "iconHeight" and field ~= "debuffIconWidth" and field ~= "debuffIconHeight"
                and not (key == "objectives" and field == "y") then
                assert(value == ref, key .. "." .. field .. " not upgraded")
            end
        end
    end
    CheckHUD(upgraded, forever, 1950)
    upgraded.xpBar.showSession = true
    Suite.Suite.Migrate(old)
    assert(upgraded.xpBar.showSession and upgraded.xpBar.width == 457 and upgraded.minimap.size == 183)
    -- Both counters move together. Disabling them must not discard a customized layout.
    local changes = {
        infoFPSAnchor = 6, infoFPSWidth = 180, infoFPSSize = 21, infoFPSX = 62, infoFPSY = 38,
        infoLatencyAnchor = 8, infoLatencyWidth = 134, infoLatencySize = 19, infoLatencyX = -33, infoLatencyY = 24,
        infoFPS = true, infoLatency = true, infoStatusColors = false,
    }
    local function CheckCounters(db, label, roundTrip)
        local before = Copy(db.modules.minimap)
        local function Check(result)
            assert(result.revision == Suite.Suite.MigrationRevision and result.modules.xpBar.displayStyle == 4)
            for key in pairs(changes) do
                assert(result.modules.minimap[key] == before[key], label .. " changed " .. key)
            end
        end
        if roundTrip then
            local saved = { suite = db }
            local imported = assert(Suite.ProfileIO.PrepareTable(saved, false))
            Check(imported.suite)
            Suite.Suite.Normalize(saved)
            Check(db)
            Suite.Suite.Normalize(saved)
        else
            Suite.Suite.Migrate(db)
        end
        Check(db)
    end
    local hidden, counters = Legacy()
    local map = counters.minimap
    map.infoFPSWidth, map.infoFPSSize, map.infoFPSX, map.infoFPSY, map.infoLatencySize = 180, 21, 62, 38, 19
    CheckCounters(hidden, "hidden counters", true)
    for key, value in pairs(changes) do
        local db = Legacy()
        db.modules.minimap[key] = value
        CheckCounters(db, key)
        local marked = Legacy()
        marked.moduleState = { minimap = { edited = { [key] = true } } }
        CheckCounters(marked, "edited " .. key, key == "infoFPS")
    end
    local sparse = Legacy()
    sparse.modules.minimap.infoStatusColors, sparse.modules.minimap.infoLatencySize = nil, nil
    Suite.Suite.Migrate(sparse)
    assert(sparse.modules.minimap.infoFPS and sparse.modules.minimap.infoLatencySize == 10, "missing settings blocked upgrade")
    local noAnchor = Legacy()
    noAnchor.modules.minimap.infoFPSAnchor = nil
    Suite.Suite.Migrate(noAnchor)
    assert(not noAnchor.modules.minimap.infoFPS and not noAnchor.modules.minimap.infoLatency)
    local custom, kept = Legacy()
    kept.minimap.infoCoordinatesY, kept.playerAuras.x, kept.xpBar.hideBlizzard = -75, -100, false
    kept.xpBar.xpTextSize, kept.xpBar.customRested, kept.minimap.infoLocationColor = 13, "ccdd00", "ff1100"
    kept.questProgress.y, kept.announcements.x, kept.nameplates.enemyTargetStyle = -33, 180, 7
    Suite.Suite.Migrate(custom)
    assert(kept.questProgress.y == -33 and kept.announcements.x == 180 and kept.nameplates.enemyTargetStyle == 7)
    assert(kept.minimap.infoCoordinatesY == -75 and kept.playerAuras.x == -100 and not kept.xpBar.hideBlizzard)
    assert(kept.xpBar.xpTextSize == 13 and kept.xpBar.customRested == "ccdd00" and kept.minimap.infoLocationColor == "ff1100")
    local customColors, variant = Legacy()
    variant.nameplates.enemyCastSize, variant.nameplates.neutralCasterColor = 17, "ffaaff"
    variant.questProgress.progressColor = "aaaaaa"
    Suite.Suite.Migrate(customColors)
    assert(variant.nameplates.enemyCastSize == 17 and variant.nameplates.neutralCasterColor == "ffaaff")
    assert(variant.questProgress.progressColor == "aaaaaa")
    local customNotices, notices = Legacy()
    notices.questProgress.duration, notices.questProgress.spacing = 10, 16
    notices.questProgress.maxNotices, notices.questProgress.textSize = 4, 21
    Suite.Suite.Migrate(customNotices)
    assert(notices.questProgress.duration == 10 and notices.questProgress.spacing == 16
        and notices.questProgress.maxNotices == 4 and notices.questProgress.textSize == 21,
        "Nexus upgrade overwrote customized quest notice fields")
    assert(notices.questProgress.cardStyle == 2 and notices.questProgress.borderColor == "394557",
        "Nexus upgrade skipped untouched quest notice fields")
    Suite.Suite.Migrate(customNotices)
    assert(notices.questProgress.duration == 10 and notices.questProgress.textSize == 21)
    local other, untouched = Legacy()
    untouched.xpBar.customFill = "776688"
    Suite.Suite.Migrate(other)
    assert(untouched.minimap.infoCoordinatesY == -4 and untouched.xpBar.displayStyle == 1 and untouched.playerAuras.x == -205)
    MSUF_Profiles_ImportIntoNewProfile = function(name, text)
        assert(text == offered, "Core and Suite did not import the same frames")
        local db = Copy(fixtures[text].payload)
        MSUF_GlobalDB.profiles[name], MSUF_ActiveProfile, MSUF_DB = db, name, db
        return true
    end
    assert(Suite.API.OpenInstaller())
    local window = MSUFSuiteInstallFrame
    H.Way(window, "full")
    H.Click(window.nexus)
    H.RunTimers()
    assert(window.nexus.chosen and window.layoutPreview.layoutScene.layout == "nexus")
    assert(MSUF_DB == previous and not window.colors[1]:IsShown())
    for _, size in ipairs({ {2133.33,1200}, {2560,1440}, {1920,1080}, {1600,900}, {1920,720}, {1280,720}, {1024,768} }) do
        local view = {width=size[1],height=size[2]}
        local scene = Suite.InstallerPreviewModel.Build(profile, frames, "nexus", nil, view)
        local function Center(rect) return rect.x + rect.width / 2 end
        local function Right(rect) return rect.x + rect.width end
        local function Bottom(rect) return rect.y + rect.height end
        assert(math.abs(Center(scene.playerPower) - Center(scene.resource)) < 1)
        assert(math.abs(Center(scene.playerPower) - size[1]/2) < 1)
        assert(Right(scene.player) < scene.playerPower.x and Right(scene.playerPower) < scene.target.x)
        assert(Right(scene.pet) < scene.playerPortrait.x and Right(scene.targetPortrait) < scene.targettarget.x)
        assert(Bottom(scene.resource) < scene.playerPower.y and Bottom(scene.playerPower) < scene.cooldowns.y)
        assert(Bottom(scene.cooldowns) < scene.utilityCooldowns.y)
        assert(Bottom(scene.utilityCooldowns) + scene.utilityCooldowns.height < scene.playerCast.y)
        assert(Bottom(scene.playerCast) < scene.bar2.y and Bottom(scene.bar2) < scene.bar1.y)
        assert(Right(scene.chat) < scene.bar1.x and Right(scene.bar1) < scene.w1.x)
        assert(Right(scene.bar11) < scene.bar12.x and Bottom(scene.playerCast) < scene.bar11.y)
        assert(Bottom(scene.bar11) < scene.bar2.y and not scene.bar4 and not scene.bar5)
        CheckTracker(scene.quests.config)
        assert(Bottom(scene.quests) < scene.w1.y and Bottom(scene.minimap) < scene.quests.y)
        for _, name in ipairs({"focusPortrait", "bossPortrait", "boss1Cast", "targettarget", "targetCast"}) do
            local item = assert(scene[name], name)
            assert(Right(item) + 4 <= scene.quests.x, name .. " runs into tracker at " .. size[1])
        end
        assert(Bottom(scene.boss5Cast) + 29 < scene.focus.y, "boss auras reach focus")
        assert(scene.pet.x > Right(scene.chat) or Bottom(scene.pet) + 4 < scene.chat.y, "pet reaches chat")
        local map = scene.minimap.config
        assert(map.infoLocationWidth <= map.size - 10 and map.infoClockWidth < map.size)
        assert(map.infoFPSX + map.infoFPSWidth / 2 < map.infoLatencyX - map.infoLatencyWidth / 2)
        assert(map.infoLatencyX + map.infoLatencyWidth / 2 <= map.size / 2)
        assert(Bottom(scene.minimap) + 20 + 40 + 3 <= scene.quests.y, "micro menu hit boxes reach tracker")
        local fitted = Copy(modules)
        Suite.InstallerLayout.PrepareNexus(fitted, view)
        CheckHUD(fitted, forever, size[1])
        CheckTracker(fitted.objectives)
        local optOut = { questProgress = Copy(modules.questProgress), nameplates = Copy(modules.nameplates),
            buffReminders = Copy(modules.buffReminders) }
        optOut.buffReminders.enabled = false
        optOut.questProgress.enabled, optOut.nameplates.enabled = false, false
        Suite.InstallerLayout.PrepareNexus(optOut, view)
        assert(not optOut.questProgress.enabled and not optOut.nameplates.enabled)
        assert(not optOut.buffReminders.enabled and optOut.questProgress.y == fitted.questProgress.y)
        local buffs = fitted.playerAuras
        local left = scene.minimap.x + buffs.x - 16 - buffs.perRow * (buffs.iconWidth + buffs.spacing) + buffs.spacing
        assert(left >= Right(scene.experience) + 4 and buffs.x <= -map.elementSize - map.elementDistance - 3)
        local db = Suite.InstallerProfiles.FitFrames(frames, {layout="nexus", view=view})
        CheckUnitText(db)
        CheckGroups(db, size[1], size[2], true)
        local b, q = fitted.announcements, fitted.questProgress
        local center = size[1]/2
        local zoneRight = center + 330*b.scale/100
        assert(left >= zoneRight, "auras reach zone banner")
        local r, icons = fitted.buffReminders, assert(scene.buffReminders, "no reminders in setup")
        CheckReminders(r, forever)
        assert(icons.x == r.x and icons.y == -r.y and icons.iconWidth == r.size and icons.gap == r.spacing)
        local endX = r.x + r.columns * (r.size + r.spacing) - r.spacing
        assert(-r.y >= 36 and endX + 4 <= math.min(scene.experience.x, size[1] - zoneRight),
            "full reminder row touches Dev Mode, XP or zone banner at " .. size[1])
        assert(Bottom(icons) + 6 <= -q.y or endX + 6 < center + q.x - q.width/2, "reminders touch quest updates")
        local row = 10 + math.max(q.textSize,q.countSize) + 1 + q.questTitleSize + 3 + q.barHeight + 4
        local noticesBottom = -q.y + (row + q.spacing)*q.maxNotices - q.spacing
        local bannerBottom = (-b.y + 130)*b.scale/100
        for _, name in ipairs({"gf_party","gf_raid","gf_mythicraid"}) do
            local g = db[name]
            local h = (g.height + g.spacing)*g.unitsPerColumn - g.spacing
            local top = size[2]/2 - g.offsetY - h/2
            assert(bannerBottom <= top, name .. " touches zone banner")
            assert(Bottom(icons) + 6 < top, name .. " touches reminders")
            local right = g.offsetX + g.maxColumns * (g.width + g.spacing) - g.spacing
            assert(noticesBottom < top or right < center + q.x - q.width/2, name .. " touches notices at " .. size[1])
        end
        assert(zoneRight < scene.boss.x or bannerBottom < scene.boss.y, "boss touches banner")
        assert(center + q.x + q.width/2 < scene.boss.x or noticesBottom < scene.boss.y)
        assert(q.width >= 220 and q.width <= 520 and q.maxNotices <= 2)
        assert(q.x ~= 0 or math.abs(q.width - 530*b.scale/100) < 1)
        for _, name in ipairs({"player", "target", "focus", "boss1"}) do
            local lane = db.auras3.perUnit[name]
            local unit = db[name == "boss1" and "boss" or name]
            local icon, gap = lane.layout.buffGroupIconSize, lane.layout.buffSpacing
            local count = math.min(lane.layoutShared.maxBuffs, lane.layoutShared.buffPerRow)
            assert(2 * (count * icon + (count - 1) * gap) + 2 <= unit.width, name .. " aura groups overlap")
            assert(lane.layout.buffCooldownTextSize <= 10 and lane.layout.buffGroupOffsetY <= -unit.height - 2)
        end
        assert(scene.party.count == 5 and scene.bar1.count == 12 and scene.bar2.count == 12)
        for _, rect in ipairs(scene) do
            assert(rect.x >= -1 and rect.y >= -1 and Right(rect) <= size[1]+1 and Bottom(rect) <= size[2]+1,
                rect.key .. " outside viewport " .. size[1])
        end
        local off = Suite.InstallerPreviewModel.Build(profile, frames, "nexus", {cooldownManager=false, buffReminders=false}, view)
        assert(not off.buffReminders and modules.buffReminders.enabled, "setup ignored the reminder switch")
        assert(off.playerPower and off.playerCast and not off.cooldowns and not off.utilityCooldowns)
    end
    assert(frames.player.width == 201 and modules.actionbars.bar1Size == 40, "preview changed the factory")
    local ok, reason = Suite.Installer.Apply()
    assert(ok, reason)
    assert(MSUF_ActiveProfile == "Nexus" and MSUF_GlobalDB.profiles.Default == previous)
    assert(Suite.RootDB.installation.profile == "nexus" and not Suite.RootDB.installation.uiScaleEnabled)
    local m = Suite.DB.suite.modules
    CheckHUD(m, forever, 1280)
    CheckReminders(m.buffReminders, forever)
    assert(m.buffReminders.size == 22 and m.buffReminders.spacing == 4)
    CheckTracker(m.objectives)
    assert(Suite.DB.suite.resetPreset.layout == "nexus")
    local expected, chat = Copy(m.nameplates), m.chat
    m.nameplates.enemyRoleColors = not expected.enemyRoleColors
    m.actionbars.bar1Size = 41
    local previousApply = Suite.Suite.Apply
    Suite.Suite.Apply = function() end
    assert(Suite.Suite.Reset("nameplates") and Suite.Suite.Reset("actionbars"))
    m.objectives.groupQuestsByHeader, m.objectives.illustratedGroupHeadings = false, false
    assert(Suite.Suite.Reset("objectives"))
    m.buffReminders.size, m.buffReminders.x = 53, 210
    assert(Suite.Suite.Reset("buffReminders"))
    CheckReminders(m.buffReminders, forever)
    assert(m.buffReminders.size == 22)
    CheckTracker(m.objectives)
    Suite.Suite.Apply = previousApply
    assert(m.chat == chat and m.actionbars.bar1Size == 24, "wrong reset scope or scaled layout")
    for key, value in pairs(expected) do
        assert(m.nameplates[key] == value, "wrong Nexus nameplate default: " .. key)
    end
    Suite.NameplateKinds.Resolve(m.nameplates)
    for _, side in ipairs({"enemy","neutral"}) do
        local view = Suite.NameplateKinds.Views[side]
        assert(view.enemyQuestMarker and Suite.NameplateStyle.Anchors[view.enemyQuestMarkerAnchor] == "TOPRIGHT")
        assert(view.enemyRoleColors and view.enemyTankMode and not view.enemyUnitFrameColors and view.barsOverride)
        local target = Suite.NameplateStyle.TargetConfig(view, view, side)
        assert(target.bossTargetStyle == "DOUBLE_ARROW" and target.bossTargetLayout == "BOTH_IN")
    end
    for _, id in ipairs({"questProgress","announcements","nameplates","objectives"}) do
        local rules = Suite.SuiteCatalog[id].rules
        for key in pairs(m[id]) do
            assert(modules[id][key] ~= nil or rules[key], "unregistered " .. id .. "." .. key)
        end
    end
    assert(m.actionbars.bar1Size == 24 and m.cooldownManager.ess_size == 27 and MSUF_DB.player.width == 121)
    assert(m.damageMeter.windowCount == 1 and m.chat.windowWidth == 287)
    local micro = skin.Database.GetProfile("Nexus").icons.microMenu
    assert(micro.layoutMode == "owned" and micro.visibility == "mouseover" and micro.layoutPoint == "TOPRIGHT")
    assert(m.actionbars.iconSkin == "CUSTOM" and not m.actionbars.masque and m.actionbars.buttonShape == 3)
    assert(m.actionbars.iconZoom == 7 and m.actionbars.borderSize == 1 and m.actionbars.borderColor == "272729")
    assert(-micro.layoutY == m.minimap.size - m.minimap.y + 20)
    assert(-micro.layoutY + 40 + 3 <= -m.objectives.y, "micro menu intersects tracker")
    assert(m.playerAuras.x <= -24 and m.playerAuras.x > -55 and m.playerAuras.y == 0)
    assert(m.xpBar.hideBlizzard and m.xpBar.hideBlizzardTracking and m.xpBar.displayStyle == 4)
    local receipt, upgrade = Suite.RootDB.installation, Suite.SuiteProfiles.EnsureNexusTracker
    assert(receipt.nexusTrackerRevision == 1 and not upgrade())
    receipt.nexusTrackerRevision = nil
    local t = Copy(modules.objectives)
    m.objectives = t
    t.width, t.mutedColor, t.y = 267, "aabbcc", -310
    receipt.profile = "suite"
    assert(not upgrade() and not t.illustratedGroupHeadings)
    receipt.profile = "nexus"
    H.combat = true
    assert(not upgrade() and not receipt.nexusTrackerRevision)
    H.combat = false
    assert(upgrade() and receipt.nexusTrackerRevision == 1)
    CheckTracker(t)
    assert(t.width == 267 and t.mutedColor == "aabbcc" and t.y == -310)
    t.groupReadyQuests, t.illustratedGroupHeadings = false, false
    assert(not upgrade() and not t.groupReadyQuests and not t.illustratedGroupHeadings)
    receipt.nexusTrackerRevision = nil
    t = Copy(modules.objectives)
    m.objectives = t
    Suite.Suite.ModuleState("objectives").edited = { groupUnderlines = true, entrySize = true }
    t.groupQuestsByZone, t.questZoneSort, t.questZoneOrder = true, 4, "Custom"
    assert(upgrade() and not t.groupQuestsByHeader and t.groupQuestsByZone)
    assert(t.questZoneSort == 4 and t.questZoneOrder == "Custom" and not t.questCurrentZoneFirst)
    assert(not t.groupUnderlines and t.entrySize == 13)
    Suite.Suite.ModuleState("objectives").edited = nil
    local restore = assert(Suite.SuiteProfiles.EnsureNexusBuffReminders, "missing older Nexus reminder repair")
    assert(receipt.nexusRemindersRevision == 1 and not restore())
    local oldReminders = Copy(assert(Suite.ProfileIO.PrepareProfile(Suite.BlizzardModuleCompact, false)).suite.modules.buffReminders)
    receipt.nexusRemindersRevision = nil
    m.buffReminders = Copy(oldReminders)
    m.questProgress.y = -40
    H.combat = true
    assert(not restore() and not receipt.nexusRemindersRevision)
    H.combat = false
    receipt.profile = "blizzard"
    assert(not restore() and not m.buffReminders.enabled)
    receipt.profile = "nexus"
    local before = Suite.Suite.Apply
    Suite.Suite.Apply = function() end
    assert(restore() and receipt.nexusRemindersRevision == 1)
    CheckReminders(m.buffReminders, forever)
    assert(m.buffReminders.size == 22 and m.questProgress.y == -64)
    m.buffReminders.enabled = false
    assert(not restore() and not m.buffReminders.enabled)
    receipt.nexusRemindersRevision = nil
    m.buffReminders = Copy(oldReminders)
    receipt.moduleOverrides = { buffReminders = false }
    assert(not restore() and not m.buffReminders.enabled)
    receipt.nexusRemindersRevision, receipt.moduleOverrides = nil, nil
    Suite.Suite.ModuleState("buffReminders").edited = { enabled = true }
    assert(not restore() and not m.buffReminders.enabled)
    Suite.Suite.ModuleState("buffReminders").edited = nil
    receipt.nexusRemindersRevision = nil
    m.buffReminders.x = 65
    assert(not restore() and m.buffReminders.x == 65 and not m.buffReminders.enabled)
    receipt.nexusRemindersRevision = nil
    m.buffReminders, m.questProgress.y = Copy(oldReminders), -225
    m.buffReminders.countSize, m.buffReminders.spellIDs = 18, "111"
    assert(restore() and m.buffReminders.countSize == 18 and m.buffReminders.spellIDs == "111")
    assert(m.questProgress.y == -225)
    Suite.Suite.Apply = before
end

local function CheckOldNexus(Suite, core, db)
    local host, receipt = Suite.HostBridge, Suite.RootDB.installation
    local name = Suite.Database.GetActiveProfileName()
    assert(name == "Nexus" and receipt.frameProfileName == name)
    local runs = 0
    core.ProfileRuntime.Apply = function() runs = runs + 1 end
    host.ProfileVariantServices = function()
        return core.ProfileFields, core.ProfileVariants, core.ProfileSync, core.ProfileRuntime
    end
    host.ActiveFrameProfileName = function() return name end
    host.CurrentFrameProfile = function() return db end
    host.FrameProfile = function() return db end
    local repair = assert(Suite.SuiteProfiles.EnsureNexusUnitText, "no existing Nexus repair")
    assert(receipt.nexusUnitTextRevision == 1 and not repair())
    receipt.nexusUnitTextRevision = nil
    for _, key in ipairs({"target", "focus", "boss", "pet"}) do
        local u = db[key]
        u.showPowerText, u.powerTextCenter, u.directHealthCenterOffsetY = true, "CURRENT", 0
        u.levelIndicatorOffsetX, u.levelIndicatorOffsetY = 6, 5
    end
    db.focus.directPowerCenterOffsetX = 33
    db.boss.directHealthCenterOffsetY = 7
    receipt.profile = "suite"
    assert(not repair() and db.target.showPowerText)
    receipt.profile = "nexus"
    H.combat = true
    assert(not repair() and not receipt.nexusUnitTextRevision)
    H.combat = false
    assert(repair() and runs == 1 and receipt.nexusUnitTextRevision == 1)
    assert(db.target.levelIndicatorOffsetX == 12 and db.target.levelIndicatorOffsetY >= 7)
    assert(db.focus.showPowerText and db.focus.directPowerCenterOffsetX == 33)
    assert(db.boss.showPowerText and db.boss.directHealthCenterOffsetY == 7)
    assert(db.player.showPowerText and db.player.powerTextCenter == "CURRENT")
    core.UF.Config.Refresh()
    for _, key in ipairs({"target", "pet"}) do
        local spec = core.UF.Config.GetSpec(key)
        assert(spec.power.enabled and not spec.showPowerText and spec.text.powerCenter == "NONE")
        assert(math.abs(spec.text.directHealthCenterY - spec.power.height / 2) <= .51)
    end
    db.target.showPowerText, db.target.powerTextCenter, db.target.directHealthCenterOffsetY = true, "CURRENT", 0
    assert(not repair() and db.target.showPowerText and runs == 1)
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local World = dofile(host .. "/tools/tests/client_world.lua")
    local world = World.New(host, client)
    local env = world.env
    env.GetNumSubgroupMembers = function() return 0 end
    local load = world.LoadFile
    function world:LoadFile(path, addon, namespace)
        local ok, message = load(self, path, addon, namespace)
        if path:match("/State/MSUF_ProfileRuntime.lua$") then self.core.ProfileRuntime.Apply = function() end end
        return ok, message
    end
    world:Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and failure.message)
    local core = world.core
    local function Public(name)
        return core[name] or (core.PublicGlobals and core.PublicGlobals[name]) or env[name]
    end
    core.ExportPublic("MSUF_TryDecodeCompactString", function(text)
        if fixtures[text] then return Copy(fixtures[text]) end
    end)
    if core.DecodeShippedCompactString then core.DecodeShippedCompactString = Public("MSUF_TryDecodeCompactString") end
    Public("MSUF_InitProfiles")()
    local okCinema, errCinema = Public("MSUF_Profiles_ImportIntoNewProfile")("Cinematic", CINEMA_COMPACT)
    assert(okCinema, errCinema)
    Public("MSUF_EnsureDB")()
    core.UF.Config.Refresh()
    local hero, pet = core.UF.Config.GetSpec("player"), core.UF.Config.GetSpec("pet")
    assert(hero.load.hideOutOfCombatNoTarget and pet.load.hideOutOfCombatNoTarget)
    assert(not hero.load.showWhenInjured and hero.alpha.fadeIn)
    local other = core.UF.Config.GetSpec("target")
    assert(not hero.portrait.enabled and not other.portrait.enabled and not hero.power.detached)
    assert(hero.width==172 and hero.height==18 and other.width==hero.width and other.height==hero.height)
    assert(hero.text.directLayout and other.text.directLayout)
    assert(hero.text.directNamePoint=="LEFT" and hero.text.healthRight=="PERCENT")
    assert(other.text.directNamePoint=="RIGHT" and other.text.healthLeft=="PERCENT")
    assert(hero.text.directNameWidth<=hero.width-62 and other.text.directNameWidth<=other.width-62)
    assert(not env.MSUF_DB.bars.slantedBarsEnabled and env.MSUF_DB.target.frameBarShape == "SQUARE")
    local imported, why = Public("MSUF_Profiles_ImportIntoNewProfile")("Portrait Focused Glow", GLOW_COMPACT)
    assert(imported, why)
    Public("MSUF_EnsureDB")()
    local player, target = env.MSUF_DB.player, env.MSUF_DB.target
    assert(player.width == 276 and target.width == 276 and target.reverseFillBars)
    assert(player.portraitShape == "CIRCLE" and player.portraitPlacement == "DETACHED")
    assert(target.portraitOffsetX == -188 and player.portraitOffsetX == 188)
    core.UF.Config.Refresh()
    local spec = core.UF.Config.GetSpec("player")
    assert(spec.power.detached and spec.power.textOnDetached and spec.text.powerCenter == "CURRENT")
    assert(spec.power.detachedLevel < player.texLayer3Level and player.texLayer3Level < spec.text.powerLayer)
    assert(player.texLayer3Enabled and player.texLayer3AnchorTarget == "POWER")
    assert(player.texLayer3CustomTexturePath:find("GlowPower.tga", 1, true))
    for role, row in pairs({ Player = player, Target = target }) do
        assert(row.frameBarShape == "ROUNDED" and row.portraitBorderArt == "FLAT")
        assert(row.texLayer2Enabled and row.texLayer2AnchorTarget == "FRAME")
        local edge = role == "Player" and "GlowHealth.tga" or "GlowTargetBar.tga"
        assert(row.texLayer2CustomTexturePath:find(edge, 1, true))
        assert(row.texLayerEnabled and row.texLayerAnchorTarget == "PORTRAIT")
        assert(row.texLayerCustomTexturePath:find("Glow" .. role .. ".tga", 1, true))
        assert(row.texLayerWidth == (role == "Player" and 94 or 142) and row.texLayerHeight == row.texLayerWidth)
    end
    for _, text in ipairs({ FRAME_COMPACT, "MSUF3:fit" }) do
        local width = text == "MSUF3:fit" and 121 or 201
        local ok, reason = Public("MSUF_Profiles_ImportIntoNewProfile")("Nexus " .. width, text)
        assert(ok, reason)
        Public("MSUF_EnsureDB")()
        local config = core.UF.Config
        config.Refresh()
        local p, t = config.GetSpec("player"), config.GetSpec("target")
        assert(p.width == width and t.width == width and p.health.mode == "class")
        assert(p.portrait.side == "LEFT" and t.portrait.side == "RIGHT")
        assert(p.portrait.shape == "SQUARE" and t.portrait.shape == "SQUARE")
        assert(p.power.detached and not p.power.detachedAnchorClass and p.power.detachedX == -p.offsetX)
        assert(p.power.detachedWidth == env.MSUF_DB.bars.classPowerWidth)
        assert(p.text.healthCenter == "CURPERCENT" and t.text.healthCenter == "CURPERCENT")
        assert(p.showPowerText and p.text.powerCenter == "CURRENT" and p.power.textOnDetached)
        for _, name in ipairs({"target", "focus", "boss1", "pet"}) do
            local spec = config.GetSpec(name)
            assert(spec.power.enabled and not spec.showPowerText and spec.text.powerCenter == "NONE", name .. " compiled power text")
            assert(math.abs(spec.text.directHealthCenterY - spec.power.height / 2) <= .51, name .. " compiled health offset")
        end
        assert(env.MSUF_DB.general.castbarPlayerDetached and not env.MSUF_DB.general.anchorToCooldown)
        assert(not env.MSUF_DB.general.globalUiScaleValue)
        CheckGroups(env.MSUF_DB, width == 121 and 1280 or 2134, width == 121 and 720 or 1200, text == "MSUF3:fit")
        local db = env.MSUF_DB
        if text == "MSUF3:fit" then
            local old = db.general.fontKey
            for _, face in ipairs({ "FRIZQT", "EXPRESSWAY" }) do
                db.general.fontKey = face
                for _, key in ipairs({ "player", "target", "gf_party", "gf_raid", "nameplates" }) do
                    local scope = db[key]
                    if scope then
                        assert(not scope.fontOverride, key .. " replaced the shared font")
                        if core.UF.FontScopedValue then
                            assert(core.UF.FontScopedValue(scope, db.general, "fontKey") == face, key .. " ignored Shared")
                        end
                    end
                end
            end
            db.general.fontKey = old
        end
        assert(core.Client.SupportsGroupKind("mythicraid") == (client == "Mainline"))
        for _, kind in ipairs({"party", "raid", "mythicraid"}) do
            if core.Client.SupportsGroupKind(kind) then
                local g = env.MSUF_DB["gf_" .. kind]
                for _, role in ipairs({"TANK", "HEALER"}) do
                    local path = core.GF.GetRoleTexture(kind, role)
                    assert(path and path:find("MSUFRoles", 1, true), kind .. " " .. role .. " custom role missing")
                end
                local limit = core.GF.ResolveNameTruncation(kind)
                if text == "MSUF3:fit" and not core.UF.FontKeyOwned then
                    local narrowest = math.min(db.gf_party.nameMaxChars, db.gf_raid.nameMaxChars, db.gf_mythicraid.nameMaxChars)
                    assert(limit == narrowest and limit > 0, kind .. " lost the shared name limit")
                else
                    assert(limit == g.nameMaxChars, kind .. " name override lost")
                end
                local count = kind == "party" and 5 or kind == "raid" and 40 or 20
                local _, _, w, h = core.GF.GetGridMetrics(kind, count)
                assert(w == (g.width + g.spacing) * math.ceil(count / g.unitsPerColumn) - g.spacing)
                assert(h == (g.height + g.spacing) * g.unitsPerColumn - g.spacing)
            end
        end
    end
    CheckOldNexus(installed[client == "Forever"], core, env.MSUF_DB)
end
print("Nexus imports, preview and scaled installation passed for Retail and Forever")
"""


def main():
    root = Path(sys.argv[1]).resolve()
    host = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root.parent / "MidnightSimpleUnitFrames-7.0"
    fixtures = {}
    file = PRESETS / "NexusFactory.lua"
    for part, build, prefix in (("Frames", nexus.frames, "MSUF3:"), ("Module", nexus.modules, "MSUFM1:MSUF3:"),
                                 ("Skin", nexus.skin, "MSKIN1:")):
        compact = literal(file, "Suite.Nexus" + part + "Compact")
        value = decode(compact, prefix)
        assert value == decode(build(), prefix), f"Nexus {part} is out of sync"
        if part == "Frames":
            frames = compact
        assert b"actionBarKeys" not in value
        fixtures[compact[7:] if part == "Module" else compact] = value
    glow = literal(PRESETS / "GlowFactory.lua", "Suite.GlowFramesCompact")
    fixtures[glow] = decode(glow, "MSUF3:")
    cinema = literal(PRESETS / "CinematicFactory.lua", "Suite.CinematicFramesCompact")
    fixtures[cinema] = decode(cinema, "MSUF3:")
    old_module = literal(PRESETS / "BlizzardFactory.lua", "Suite.BlizzardModuleCompact")
    fixtures[old_module[7:]] = decode(old_module, "MSUFM1:MSUF3:")
    defaults = host / "MidnightSimpleUnitFrames/State/Defaults"
    for name, key in (("FactoryData", "FACTORY"), ("ForeverFactory", "FOREVER_FACTORY")):
        compact = literal(defaults / f"MSUF_Defaults_{name}.lua", f"MSUF.MSUF_{key}_DEFAULT_PROFILE_COMPACT")
        fixtures[compact] = decode(compact, "MSUF3:")
    script = CHECK.replace("FIXTURES", lua_literal(fixtures), 1).replace("FRAME_COMPACT", lua_literal(frames), 1)
    script = script.replace("CINEMA_COMPACT", lua_literal(cinema), 1)
    script = script.replace("GLOW_COMPACT", lua_literal(glow), 1)
    return subprocess.run([LUA, "-", str(root), str(host)], input=script, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
