"""Verify the Wayfarer installer and the shipped frame profile on both Suite clients."""
import subprocess
import sys
from pathlib import Path

from suite_factory_profile_smoke import LUA, lua_literal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_forever_factory_preview import decode
from build_modern_dark_factory import literal
from factory_sources import factory_file

CHECK = r"""
local root, host = arg[1], arg[2]
local fixtures = FIXTURES
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local Copy

for _, forever in ipairs({ false, true }) do
    _G.MapkoSkin = nil
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1280, uiHeight = 720,
        addons = { MSUF_Suite_Skin = true } })
    local skin = H.FakeSkin()
    local native = { nameplateShowAll = "0", nameplateCastBarDisplay = "\2@" }
    C_CVar.GetCVar = function(key) return native[key] end
    C_CVar.SetCVar = function(key, value) native[key] = value end
    skin.ProfileIO.PrepareProfile = function(text)
        assert(text == Suite.WayfarerSkinCompact)
        return Suite.CopyValue(assert(fixtures[text]).payload)
    end
    MSUF_TryDecodeCompactString = function(text)
        local envelope = fixtures[text]
        if envelope then return Suite.CopyValue(envelope) end
    end
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    Copy = Suite.CopyValue
    local previous = MSUF_DB
    -- The setup presets load on first use (Core/Presets.lua).
    local frameCompact = Suite.Presets.Get("WayfarerFramesCompact")
    local frames = assert(Suite.HostBridge.FactoryFramePreview("wayfarer"))
    local encode = MSUF_EncodeCompactTable
    MSUF_EncodeCompactTable = function(data, prefix)
        if data.kind ~= "all" then return encode(data, prefix) end
        assert(prefix == "MSUF3" and data.payload.target.width == 318 and data.auraClient == "Forever")
        fixtures["MSUF3:wayfarer-fit"] = Copy(data)
        return "MSUF3:wayfarer-fit"
    end
    local offered
    for _, preset in ipairs(Suite.API.GetSetupFramePresets()) do
        if preset.name == "Wayfarer" then offered = preset.compact end
    end
    assert(offered == "MSUF3:wayfarer-fit" and not fixtures[frameCompact].payload.focus.threatIndicatorAnchor)
    local fitted = fixtures[offered].payload
    assert(fitted.gf_raid.auras.debuff.anchor == "BOTTOMLEFT" and fitted.gf_party.auras.buff.max == 3)
    if forever then
        assert(fitted.focus.threatIndicatorOffsetX < -fitted.focus.width and fitted.boss.directNameWidth >= 36)
    else
        assert(fitted.focus.threatIndicatorAnchor == frames.focus.threatIndicatorAnchor)
    end
    MSUF_Profiles_ImportIntoNewProfile = function(name, text)
        assert(text == offered, "Quick Setup and Suite Setup use different frames")
        local copy = Suite.CopyValue(assert(fixtures[text].payload))
        MSUF_GlobalDB.profiles[name], MSUF_ActiveProfile, MSUF_DB = copy, name, copy
        return true
    end
    assert(Suite.API.OpenInstaller())
    local window = MSUFSuiteInstallFrame
    H.Way(window, "full")
    H.Click(window.modernDark)
    H.Click(window.colors[2])
    H.Click(window.wayfarer)
    H.RunTimers()
    assert(window.wayfarer.chosen and window.layoutPreview.layoutScene.layout == "wayfarer")
    assert(not window.colors[2]:IsShown() and window.colorChoice == "authored")
    assert(MSUF_DB == previous and Suite.Database.GetActiveProfileName() == "Default")

    local profile = assert(Suite.ProfileIO.PrepareProfile(Suite.WayfarerModuleCompact, false))
    local navigation = profile.suite.modules.navigationHUD
    assert(navigation and navigation.enabled and navigation.showCompass, "Wayfarer omitted the compass")
    local api = { NS = Suite, Suite = Suite.Suite, BuffReminders = {} }
    assert(loadfile(root .. "/MSUF_Suite_BuffReminders/Visuals.lua"))("MSUF_Suite_BuffReminders", api)
    local reminder = profile.suite.modules.buffReminders
    assert(reminder.enabled and api.BuffReminders.ScreenPoint(reminder) == "TOPLEFT")
    assert(reminder.anchorTarget == "" and not reminder.followCursor)
    for _, width in ipairs({ 1024, 1280, 1920, 2560 }) do
        local scene = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", nil,
            { width = width, height = math.max(720, width * 9 / 16) })
        assert(scene.player.x < scene.target.x and scene.target.x + scene.target.width < scene.minimap.x)
        local compass = assert(scene.compass, "Wayfarer did not preview its compass")
        assert(compass.module == "navigationHUD" and compass.width == 260 and compass.fillColor == "a28655")
        assert(compass.x + compass.width / 2 == width / 2)
        assert(compass.compassArt and compass.compassArt:match("WayfarerCompass%.tga$"))
        local row = assert(scene.buffReminders)
        assert(row.module == "buffReminders" and row.x == reminder.x and row.y == -reminder.y)
        assert(row.x == scene.player.x and row.y >= 22)
        for count = 1, 12 do
            local w, h = api.BuffReminders.IconGeometry(reminder, count)
            assert(row.x + w + 8 <= compass.x and row.y + h <= scene.player.y - 24)
            if count == row.count then assert(w == row.width and h == row.height) end
        end
        local off = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", { buffReminders = false },
            { width = width, height = scene.height })
        assert(not off.buffReminders and reminder.enabled)
        assert(compass.y >= 0 and compass.y + compass.height <= scene.target.y - 18,
            "compass covers the target name")
        assert(compass.x > scene.player.x + scene.player.width and compass.x + compass.width < scene.minimap.x)
        local cast = scene.playerCast
        assert(cast.x + cast.width / 2 == width / 2 and cast.width == 196 and cast.height == 22)
        assert(cast.y == scene.height / 2 + 160 and cast.y + cast.height + 4 <= scene.cooldowns.y)
        if forever then
            assert(scene.mainSwing.x == cast.x and scene.offSwing.width == cast.width)
            assert(scene.mainSwing.y + scene.mainSwing.height < scene.offSwing.y)
            assert(scene.offSwing.y + scene.offSwing.height + 5 == cast.y)
        else
            assert(not scene.mainSwing and not scene.offSwing)
        end
        local playerAuras = frames.auras3.perUnit.player.layout
        local auraTop = scene.player.y - playerAuras.buffGroupOffsetY
        assert(auraTop + playerAuras.debuffGroupIconSize < scene.pet.y)
        assert(scene.targetCast.y >= scene.target.y + scene.target.height + 18)
        assert(scene.target.fillColor == "b84038", "the Wayfarer preview sampled a friendly target")
        assert(scene.minimap.x + scene.minimap.width == scene.data1.x + scene.data1.width)
        assert(scene.data1.width == 290 and scene.data1.x == scene.quests.x)
        assert(scene.minimap.width == (scene.height == 720 and 178 or 290))
        assert(scene.minimap.artwork:match("WayfarerMinimapFrame%.tga$"))
        assert(scene.minimap.y + scene.minimap.height == scene.data1.y)
        assert(scene.data1.y + scene.data1.height < scene.quests.y)
        assert(scene.quests.y + scene.quests.height <= scene.height)
        assert(scene.raid.kind == "grid" and scene.raid.columns == 5 and scene.raid.count == 40)
        assert(scene.raid.barMask:match("both_up%.png$") and scene.playerCast.barEdge:match("right_up%.png$"))
        assert(scene.raid.x >= 0 and scene.raid.x + scene.raid.width < scene.boss.x)
        assert(scene.pet.y + scene.pet.height < scene.raid.y, "pet covered the lead raid row")
        assert(scene.targettarget.y + scene.targettarget.height < scene.boss.y, "target of target covered the boss stack")
        assert(scene.raid.y + scene.raid.height < scene.chat.y, "raid preview covered chat")
        assert(scene.boss.x + scene.boss.width < scene.minimap.x, "boss preview covered the right column")
        for index = 1, 5 do
            local boss = index == 1 and scene.boss or scene["boss" .. index]
            local cast = scene["boss" .. index .. "Cast"]
            assert(boss.x == scene.boss.x and boss.y == scene.boss.y + (index - 1) * 64)
            assert(cast.x == boss.x and cast.width == boss.width and cast.y == boss.y + boss.height + 3)
            assert(boss.barMask:match("left_down%.png$") and cast.barEdge == boss.barEdge)
        end
        assert(scene.bar1 and scene.bar2 and scene.bar3 and not scene.bar4)
        assert(scene.cooldowns.y + scene.cooldowns.height + 8 == scene.bar3.y)
        assert(scene.bar11.x + scene.bar11.width < math.min(scene.cooldowns.x, cast.x))
        assert(scene.bar12.x > math.max(scene.cooldowns.x + scene.cooldowns.width, cast.x + cast.width))
        assert(scene.bar11.y + scene.bar11.height < scene.bar3.y and scene.bar12.y == scene.bar11.y)
        local heal, damage = scene.w1, scene.w2
        assert(heal.x == damage.x and heal.width == damage.width and heal.x + heal.width == width - 28)
        assert(damage.y + damage.height + 4 == heal.y and heal.y + heal.height == scene.height - 8)
        assert(heal.height == damage.height and (heal.height - 20) % 16 == 0)
        assert(scene.quests.y + scene.quests.height + 6 <= damage.y)
        assert(scene.bar1.x + scene.bar1.width + 16 <= heal.x)
        local hidden = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", { damageMeter = false },
            { width = width, height = scene.height })
        assert(not hidden.w1 and not hidden.w2 and hidden.minimap.width == 290)
        assert(hidden.quests.height == (scene.height == 720 and 240 or 370))
        local noRolls = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", { lootRolls = false },
            { width = width, height = scene.height })
        assert(noRolls.minimap.width == 290 and noRolls.minimap.y == 24)
        assert(profile.suite.modules.damageMeter.w1Height == 132, "preview changed the factory")
        local bossAura = frames.auras3.perUnit.boss5.layout
        assert(scene.boss5.y - bossAura.buffGroupOffsetY + bossAura.buffGroupIconSize < scene.cooldowns.y,
            "boss auras cover the centered cooldown row")
        local noCooldowns = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", { cooldownManager = false },
            { width = width, height = scene.height })
        assert(not noCooldowns.cooldowns and noCooldowns.bar3.y == scene.bar3.y)
        assert(scene.experience.x == scene.bar1.x and scene.experience.width == scene.bar1.width)
        for _, bar in ipairs({ scene.bar1, scene.bar2, scene.bar3 }) do
            assert(bar.x == scene.bar1.x and bar.width == scene.bar1.width and bar.count == 12,
                "action rows must share one centered grid")
        end
        local bars = profile.suite.modules.actionbars
        local gap = scene.bar1.y - bars.bar1BackgroundPaddingY - scene.experience.y - scene.experience.height
        assert(gap == 4 and scene.experience.y - scene.bar2.y - scene.bar2.height - bars.bar2BackgroundPaddingY == gap)
        assert(scene.bar2.y - bars.bar2BackgroundPaddingY - scene.bar3.y - scene.bar3.height
            - bars.bar3BackgroundPaddingY == gap, "the visible rows have uneven spacing")
        assert(scene.chat.x + scene.chat.width < scene.bar1.x or scene.chat.y + scene.chat.height < scene.bar3.y)
        local noXP = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", { xpBar = false },
            { width = width, height = scene.height })
        assert(not noXP.experience and noXP.bar1.y == scene.bar1.y)
        local noFooter = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", { dataTexts = false },
            { width = width, height = scene.height })
        assert(noFooter.quests.y == noFooter.minimap.y + noFooter.minimap.height + 10 and not noFooter.data1)
    end

    -- Exercise both sides of the breakpoints, including non-16:9 UI scales.
    local source = profile.suite.modules
    for _, width in ipairs({ 1024, 1263, 1264, 1280, 1440, 1920, 2560 }) do
        for _, height in ipairs({ 720, 751, 765, 766, 800, 890, 893, 894, 900, 1080, 1440 }) do
            local view = { width = width, height = height }
            local m = {}
            for _, id in ipairs({ "lootWindow", "lootRolls", "chat", "minimap", "objectives", "damageMeter" }) do
                m[id] = Suite.CopyValue(source[id])
            end
            Suite.InstallerLayout.PrepareWayfarer(m, view)
            local scene = Suite.InstallerPreviewModel.Build(profile, frames, "wayfarer", nil, view)
            local feed, rolls, chat = m.lootWindow, m.lootRolls, m.chat
            assert(feed.feedPoint == 7 and feed.feedGrowth == 2 and feed.feedX == scene.chat.x)
            local feedBottom = height - feed.feedY
            local feedTop = feedBottom - feed.feedRows * (feed.rowHeight + feed.rowGap)
                + feed.rowGap - feed.subtitleSize - 6
            assert(feedTop >= scene.raid.y + scene.raid.height + 3 and feed.rowHeight >= feed.iconSize + 2)
            assert(feedBottom + 4 <= scene.chat.y)
            assert(scene.chat.x + scene.chat.width + 16 <= scene.bar1.x)
            assert(scene.chat.x + scene.chat.width + 16 <= scene.bar11.x)
            assert(scene.chat.width == math.min(352, math.floor(width / 2) - 248))
            assert(chat.lockWindowSize and chat.windowHeight >= 80 and chat.windowHeight <= 96)
            assert(scene.chat.height == chat.windowHeight + 10 + 20 + 4 + 30)
            if height >= 800 then assert(scene.chat.height == 160) end
            assert(not chat.inputTop and chat.windowY - chat.padding - 2 - chat.inputHeight >= 42)
            assert(scene.minimap.width == m.minimap.size and scene.minimap.y == -m.minimap.y)
            local rollHeight = rolls.maxRows * (math.max(rolls.rowHeight, rolls.fontSize + 43) + rolls.rowGap) - rolls.rowGap
            local scale = rolls.scale / 100
            assert(rolls.maxRows >= 2 and rolls.maxRows <= 4 and rolls.width >= 300)
            if rolls.point == 7 then
                local bottom = height - rolls.y
                assert(rolls.growth == 2 and rolls.x == feed.feedX and bottom + 8 <= feedTop)
                assert(bottom - rollHeight > scene.raid.y + scene.raid.height)
            else
                assert(rolls.point == 9 and rolls.growth == 2)
                local bottom = height - rolls.y * scale
                local left = width + (rolls.x - rolls.width) * scale
                assert(bottom - rollHeight * scale >= scene.quests.y + scene.quests.height + 4)
                assert(bottom + 5 <= scene.w2.y and left > scene.boss.x + scene.boss.width)
                assert(left > scene.playerCast.x + scene.playerCast.width)
            end
            local pet = source.combatPetStatus
            local top = -pet.y * pet.scale / 100
            assert(pet.point == 1 and pet.x * pet.scale / 100 == scene.player.x)
            assert(top > scene.resource.y + scene.resource.height)
            assert(top + 34 * pet.scale / 100 < scene.player.y - frames.auras3.perUnit.player.layout.buffGroupOffsetY)
            local free = { lootWindow = Suite.CopyValue(source.lootWindow), lootRolls = Suite.CopyValue(source.lootRolls) }
            free.lootRolls.enabled = false
            Suite.InstallerLayout.PrepareWayfarer(free, view)
            local passive = free.lootWindow
            local full = passive.feedRows * (passive.rowHeight + passive.rowGap) - passive.rowGap + passive.subtitleSize + 6
            assert(height - passive.feedY - full > scene.raid.y + scene.raid.height)
        end
    end
    assert(source.minimap.size == 290 and source.chat.windowHeight == 96 and source.chat.windowWidth == 332 and source.lootRolls.point == 7)
    assert(source.lootWindow.feedRows == 3 and source.lootWindow.rowHeight == 36)

    local ok, reason = Suite.Installer.Apply()
    assert(ok, reason)
    assert(MSUF_DB ~= previous and MSUF_ActiveProfile == "Wayfarer")
    assert(MSUF_DB.general.UIScale.Enabled == false and MSUF_DB.general.globalUiScaleValue == nil)
    assert(MSUF_GlobalDB.profiles.Default == previous)
    local receipt = Suite.RootDB.installation
    assert(receipt.profile == "wayfarer" and receipt.look == "authored")
    assert(not receipt.uiScaleEnabled and #H.appliedScales == 0, "setup resized the interface with UI scaling off")
    assert(C_CVar.GetCVar("nameplateShowAll") == "1" and C_CVar.GetCVar("nameplateCastBarDisplay") == "\2_")
    local modules = Suite.DB.suite.modules
    for id, config in pairs(modules) do
        for key, rule in pairs(Suite.SuiteCatalog[id].rules) do
            if rule.font then assert(not config[key] or config[key] == "", id .. "." .. key .. " locks the face") end
        end
    end
    assert(not Suite.DB.nameplateShared.nameplates.fontKey and modules.chat.colorMentionNames)
    for _, key in ipairs({ "macroBuilder", "combatPetStatus", "dialogKeys",
        "merchantQuestNeeds", "itemCounts", "lootVendorRules", "merchantLevel" }) do
        assert(modules[key] and modules[key].enabled, "Wayfarer did not enable " .. key)
    end
    if forever then assert(modules.questRewardValue.enabled) end
    assert(modules.dialogKeys.useSpace and modules.dialogKeys.numberChoices)
    assert(modules.combatPetStatus.showMissing and modules.combatPetStatus.showDead)
    assert(modules.lootVendorRules.itemIDs == "" and not modules.lootVendorRules.includeGear)
    local loot, rolls, meter = modules.lootWindow, modules.lootRolls, modules.damageMeter
    assert(loot.enabled and loot.window and loot.feed and loot.epicGlow and loot.look == 6 and loot.iconBorder)
    assert(rolls.point == 9 and rolls.width == 320 and rolls.maxRows == 2 and rolls.y == 170)
    assert(modules.minimap.size == 178 and modules.objectives.y == -234)
    assert(loot.feedRows == 1 and loot.feedY == 214 and modules.chat.windowHeight == 80)
    assert(modules.combatPetStatus.look == 6 and modules.combatPetStatus.point == 1)
    do
        local hud, timer, events, target, inside = nil, nil, {}, false, false
        local oldInstance, oldUnit, oldTimer = IsInInstance, UnitExists, C_Timer.NewTimer
        local runtime = { Public = Suite.Public, Install = function(_, module) hud = module end }
        local oldMount, oldRaid, oldFrame, oldHP, oldCurve = IsMounted, IsInRaid, CreateFrame, UnitHealthPercent, C_CurveUtil
        local oldLoaded, oldStep = Suite.Client.IsAddOnLoaded, Enum.LuaCurveType
        local mounted, raid, motion, slots, hp = false, false, 1, {}, {}
        MSUF_NS.TextureLayer = { SetHealthMotionFactor = function(value) motion = value end }
        local taxi, taxiReads, oldTaxi = false, 0, UnitOnTaxi
        UnitOnTaxi = function() taxiReads = taxiReads + 1 return taxi end
        IsMounted = function() return mounted end
        IsInRaid = function() return raid end
        Enum.LuaCurveType = { Step = 1 }
        C_CurveUtil = { CreateCurve = function()
            return { SetType = function() end, AddPoint = function(self, x, y) self[x] = y end }
        end }
        UnitHealthPercent = function(unit, _, curve)
            assert(unit == "player" and curve[.3] == 0 and curve[0] == 0 and curve[.00000001] == 1)
            return hp
        end
        Suite.Client.IsAddOnLoaded = function() return true end
        CreateFrame = function(kind, ...)
            local object = oldFrame(kind, ...)
            function object:SetAlpha(alpha) self.alpha = alpha end
            if kind == "AuraContainer" then
                function object:AddAuraSlot(key, filter, options)
                    assert(not slots[key])
                    slots[key] = filter
                    options.initializeFrame(oldFrame("Button"))
                end
            end
            return object
        end
        runtime.PrepareIconTexture = Suite.PrepareIconTexture
        runtime.CreateFrame = CreateFrame
        runtime.CreateTexture = function(parent) return parent:CreateTexture() end
        assert(loadfile(root .. "/MSUF_Suite_Modules/EditMode.lua"))("MSUF_Suite_Modules", { NS = Suite, Suite = runtime })
        assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/HUDVisibility.lua"))("MSUF_Suite_QualityOfLife", { NS = Suite, Suite = runtime })
        IsInInstance = function() return inside end
        UnitExists = function() return target end
        C_Timer.NewTimer = function(delay, callback)
            assert(delay == 4)
            timer = callback
            return { Cancel = function() timer = nil end }
        end
        hud.config, hud.active = modules.hudVisibility, true
        assert(hud.config.enabled and hud.config.mode == 3 and not hud.config.procAlerts)
        hud.context = { Event = function(_, event, callback, _, unit)
            if event:match("^UNIT_") then assert(unit == "player") end
            events[event] = callback
        end, RemoveEvent = function(_, event) events[event] = nil end }
        local factor = Suite.HUDVisibility.Factor
        hud:Enable()
        local point = hud.anchor.point
        assert(point[1] == "CENTER" and point[2] == UIParent and point[3] == "CENTER"
            and point[4] == hud.config.alertX and point[5] == hud.config.alertY, "Wayfarer HUD alert placement changed")
        assert(timer and factor("actionBars", false) == 1 and motion == 1)
        assert(hud.warning.alpha == hp and hud.config.alertY - hud.config.alertSize / 2 - 3 > -129)
        assert(slots.priority1 == "HARMFUL|CROWD_CONTROL" and slots.priority2 == "HARMFUL|IMPORTANT|!CROWD_CONTROL")
        assert(slots.priority3 == "HARMFUL|RAID_PLAYER_DISPELLABLE|!CROWD_CONTROL|!IMPORTANT" and not events.UNIT_AURA)
        hp = {}
        events.UNIT_HEALTH(hud)
        assert(hud.warning.alpha == hp and hud.size == 26)
        raid = true
        events.GROUP_ROSTER_UPDATE(hud)
        assert(hud.size == 20)
        raid = false
        events.GROUP_ROSTER_UPDATE(hud)
        assert(hud.size == 26)
        timer()
        assert(motion == .45)
        mounted, taxi = true, true
        events.PLAYER_CONTROL_LOST(hud)
        assert(factor("actionBars", false) == .6, "mount override leaked into flight paths")
        taxi = false
        events.PLAYER_MOUNT_DISPLAY_CHANGED(hud)
        assert(factor("actionBars", false) == .25 and factor("damageMeter", true) == 1)
        target = true
        events.PLAYER_TARGET_CHANGED(hud)
        assert(factor("actionBars", false) == 1 and motion == 1)
        target = false
        events.PLAYER_TARGET_CHANGED(hud)
        assert(factor("actionBars", false) == .25)
        events.PLAYER_REGEN_DISABLED(hud, "PLAYER_REGEN_DISABLED")
        assert(factor("damageMeter", false) == 1 and not hud.timer and motion == 1)
        events.PLAYER_REGEN_ENABLED(hud, "PLAYER_REGEN_ENABLED")
        assert(factor("damageMeter", false) == .25)
        mounted = false
        events.PLAYER_MOUNT_DISPLAY_CHANGED(hud)
        assert(factor("actionBars", false) == .6 and factor("actionBars", true) == 1)
        assert(factor("damageMeter", false) == .6 and factor("damageMeter", true) == 1)
        assert(factor("cooldownManager", false) == 1 and factor("dataTexts", false) == 1)
        events.PLAYER_REGEN_DISABLED(hud, "PLAYER_REGEN_DISABLED")
        assert(factor("actionBars", false) == 1)
        events.PLAYER_REGEN_ENABLED(hud, "PLAYER_REGEN_ENABLED")
        assert(hud.timer)
        timer()
        assert(factor("actionBars", false) == .6)
        target = true
        events.PLAYER_TARGET_CHANGED(hud, "PLAYER_TARGET_CHANGED")
        assert(factor("actionBars", false) == 1)
        target, inside = false, true
        events.PLAYER_ENTERING_WORLD(hud, "PLAYER_ENTERING_WORLD")
        assert(not hud.timer and factor("actionBars", false) == 1)
        hud.config = Copy(hud.config)
        hud.config.healthAlert, hud.config.priorityDebuffs, hud.config.dimMounted = false, false, false
        hud:Refresh()
        assert(not events.PLAYER_MOUNT_DISPLAY_CHANGED and not events.UNIT_HEALTH and not events.UNIT_MAXHEALTH)
        assert(not events.GROUP_ROSTER_UPDATE and not hud.anchor:IsShown())
        -- The client can take control before it sets the taxi flag.
        inside = false
        hud.config.mode, hud.config.onTaxi, hud.config.opacity = 4, true, 25
        local function Flags() if events.UNIT_FLAGS then events.UNIT_FLAGS(hud, "UNIT_FLAGS", "player") end end
        taxi, taxiReads = true, 0
        events.PLAYER_CONTROL_LOST(hud, "PLAYER_CONTROL_LOST")
        assert(not events.UNIT_FLAGS, "a known taxi left a flag listener")
        assert(taxiReads == 1 and hud.timer, "early taxi read UnitOnTaxi " .. taxiReads .. " times")
        taxi = false
        events.PLAYER_CONTROL_GAINED(hud, "PLAYER_CONTROL_GAINED")
        taxiReads = 0
        events.PLAYER_CONTROL_LOST(hud, "PLAYER_CONTROL_LOST")
        assert(taxiReads == 1 and events.UNIT_FLAGS, "late taxi control loss read UnitOnTaxi " .. taxiReads .. " times")
        Flags()
        assert(not hud.timer and factor("actionBars", false) == 1, "control loss alone dimmed the HUD")
        taxi, taxiReads = true, 0
        Flags()
        assert(hud.timer and not events.UNIT_FLAGS, "the late taxi flag did not start the dim delay")
        assert(taxiReads == 1, "late taxi confirmation read UnitOnTaxi " .. taxiReads .. " times")
        timer()
        assert(factor("actionBars", false) == .25, "the HUD is not dimmed in flight")
        taxi = false
        events.PLAYER_CONTROL_GAINED(hud, "PLAYER_CONTROL_GAINED")
        assert(factor("actionBars", false) == 1, "landing left the HUD dimmed")
        events.PLAYER_CONTROL_LOST(hud, "PLAYER_CONTROL_LOST")
        events.PLAYER_CONTROL_GAINED(hud, "PLAYER_CONTROL_GAINED")
        assert(not events.UNIT_FLAGS, "regained control kept the flag listener")
        events.PLAYER_CONTROL_LOST(hud, "PLAYER_CONTROL_LOST")
        hud.config.onTaxi = false
        hud:Refresh()
        assert(not events.UNIT_FLAGS, "the flag listener outlived its option")
        hud:Disable()
        assert(motion == 1)
        MSUF_NS.TextureLayer = nil
        Suite.Client.IsAddOnLoaded, Enum.LuaCurveType = oldLoaded, oldStep
        UnitOnTaxi = oldTaxi
        IsMounted, IsInRaid, CreateFrame, UnitHealthPercent, C_CurveUtil = oldMount, oldRaid, oldFrame, oldHP, oldCurve
        IsInInstance, UnitExists, C_Timer.NewTimer = oldInstance, oldUnit, oldTimer
    end
    do
        local c = modules.hudVisibility
        local ui = { stage = CreateFrame("Frame"), width = 300, sample = "mounted", Target = function() end }
        local api = { Suite = Suite, HUDFeaturePreview = { scenes = {} }, Tr = function(key) return key end }
        assert(loadfile(root .. "/MSUF_Suite_Options/Pages/HUD/HUDFeaturePreviewVisibility.lua"))("MSUF_Suite_Options", api)
        local scene = api.HUDFeaturePreview.scenes.hudVisibility
        scene.build(ui)
        scene.paint(ui, c)
        assert(ui.hudScopes[1].surface.alpha == .25 and ui.hudLight.alpha == .45)
        ui.sample = "combat"
        scene.paint(ui, c)
        assert(ui.hudScopes[1].surface.alpha == 1 and ui.hudLight.alpha == 1)
        assert(ui.hudAlerts:IsShown() and ui.hudMarks[1]:IsShown() and #ui.hudIcons == 3)
        ui.sample = "raid"
        scene.paint(ui, c)
        assert(ui.hudAlerts:GetScale() == 20 / 26 and ui.hudScopes[3].surface.alpha == 1)
        scene.hide(ui)
    end
    assert(rolls.enabled and rolls.epicGlow and rolls.look == 6 and rolls.showCounts and rolls.showResults and rolls.urgentTimer)
    assert(meter.enabled and meter.w1Type == 3 and meter.w2Type == 1 and meter.numberFormat == 2)
    assert(meter.look == 4 and meter.titleColor == "f1dfb8" and meter.headerIconSize <= meter.headerHeight)
    assert(meter.w2AnchorWindow == 2 and meter.w2AnchorSide == 2 and meter.w1Height == 68 and meter.w2Y == 80)
    assert(modules.objectives.height == 220)
    local compass = modules.navigationHUD
    assert(compass.enabled and compass.showCompass and compass.hideInCombat and compass.shortcutMode == 2)
    assert(compass.compassX == 0 and compass.compassY == -10 and compass.accentColor == "a28655")
    assert(modules.minimap.infoCoordinates and modules.minimap.infoClock and modules.minimap.infoLocation)
    assert(modules.minimap.styleTexture == Suite.MinimapStyleTexture.CUSTOM and modules.minimap.styleRotation == 0)
    local tracker = modules.objectives
    assert(tracker.dockBelowMinimap and tracker.groupQuestsByHeader and tracker.showQuestLogCount)
    assert(tracker.showQuestLevel and tracker.questDifficultyColor and tracker.showDungeonBadge and tracker.compactQuestRows)
    assert(tracker.questProgressColumn and tracker.groupUnderlines and tracker.objectiveSize == 13 and tracker.entrySize == 15)
    assert(tracker.animateQuestCollapse == true and modules.characterPanel.showReputationBars == true)
    local skinProfile = skin.Database.GetProfile("Wayfarer")
    assert(skin.Database.GetActiveProfileName() == "Wayfarer")
    local menu = skinProfile.icons.microMenu
    assert(menu.layoutPoint == "BOTTOMLEFT" and menu.layoutMode == "owned"
        and menu.visibility == "always" and menu.barBackground)
    Suite.NameplateKinds.Resolve(modules.nameplates)
    for _, kind in ipairs({ "enemy", "neutral", "friendlyNpc" }) do
        local view, side = Suite.NameplateKinds.Views[kind], Suite.NameplateKinds.Side[kind]
        assert(Suite.NameplateKinds.Skinned[kind] and view[side .. "QuestMarker"], kind)
        assert(Suite.NameplateStyle.Anchors[view[side .. "QuestMarkerAnchor"]] == "TOPRIGHT")
        local radius = view[side .. "QuestMarkerSize"] / 2
        assert(view[side .. "QuestOffsetX"] >= radius + 4 and view[side .. "QuestOffsetY"] >= radius + 4)
    end
    local plates = Suite.NameplateKinds.Views.enemy
    local plan = Suite.NameplateExtensions.Plan(modules.nameplates)
    assert(plan.contextEnabled and plan.kinds.enemyNpc.scale == .92 and plan.kinds.enemyPlayer.scale == 1)
    assert(modules.nameplates.targetScaleEnabled and modules.nameplates.targetScalePercent == 120)
    assert(plates.enabled and plates.targetClassResource and plates.targetUnitFrameResource and plates.enemySlantedHealth)
    assert(plates.enemy and plates.enemyCastEnabled == 2 and plates.enemyCastDisplay == 2)
    assert(plates.enemyCastWidthMode == 2 and plates.enemyCastHeight == 15 and plates.enemyCastSpellIcon
        and plates.enemyCastSpellName and plates.enemyCastTimeEnabled and plates.enemyCastTextOffsetY == 0)
    assert(plates.targetClassResourceY <= -2 * plates.enemyCastHeight
        and plates.nativeCastFillColor == "c7873d" and plates.nativeCastLockedColor == "8f4238")
    local data = modules.dataTexts
    assert(data.bar1MinimapDock and data.bar1MinimapDockGap == 0)
    assert(data.bar1Slot1Weight == 80 and data.bar1Slot2Weight == 75 and data.bar1Slot3Weight == 100
        and data.bar1Slot4Weight == 145)
    local bars, xp = modules.actionbars, modules.xpBar
    assert(bars.imported and bars.profileKeybinds)
    assert(bars.bar1Visibility == 1 and bars.bar2Visibility == 1 and bars.bar3Visibility == 1
        and bars.bar4Visibility == 6 and not bars.bar3Vertical)
    assert(xp.enabled and xp.point == 8 and xp.displayStyle == 2 and xp.hideBlizzard and xp.hideBlizzardTracking
        and xp.xpTextVisibility == 2 and xp.xpTextFormat == 2)
    assert(Suite.ExperienceBarLayout.BottomPadding(xp) == 0)
    assert(bars.borderArt == Suite.ActionBarEnum.BORDER_ART.PIXEL and bars.borderSize == 1 and bars.borderColor == xp.customBorder)
    for index = 1, 3 do
        local prefix = "bar" .. index
        assert(bars[prefix .. "ShowEmpty"] and bars[prefix .. "Background"] and bars[prefix .. "BackgroundPaddingX"] == 0)
        assert(bars[prefix .. "LeftEndcap"] == Suite.ActionBarEnum.ENDCAP.NONE
            and bars[prefix .. "RightEndcap"] == Suite.ActionBarEnum.ENDCAP.NONE)
    end
    local cooldowns = modules.cooldownManager
    assert(cooldowns.enabled and cooldowns.ess_on and not cooldowns.uti_on and cooldowns.ess_vis == Suite.CDM.VIS.COMBAT)
    assert(cooldowns.ess_maxIcons == 6 and cooldowns.ess_perRow == 6)
    assert(modules.nativeCooldownVisibility.enabled)
    assert(modules.announcements.enabled and modules.announcements.quests and modules.announcements.level
        and modules.announcements.animateBanner and modules.announcements.artStyle == 5
        and modules.announcements.bannerGleam and not modules.announcements.levelClean)
    local chat = modules.chat
    assert(chat.look == 9 and chat.headerToolbar and chat.separateHeader and not chat.toolbarHoverOnly and chat.insetBorder)
    local compact = { tabHeight = 20, padding = 10, tabPadding = 6, tabGap = 3, fontSize = 12,
        tabFontSize = 11, panelAlpha = 68, borderAlpha = 78 }
    for key, value in pairs(Suite.ChatLookPresets[9]) do
        assert(chat[key] == (compact[key] or value), "Wayfarer chat mismatch on " .. key)
    end
    assert(Suite.ChatLookPresets[9].fontSize == 15 and Suite.ChatLookPresets[9].panelAlpha == 85)
    assert(not chat.minimalChrome and not chat.animateInput and not chat.messageFading)
    assert(modules.flightTimer.displayStyle == 3 and modules.flightTimer.showStops)
    if Suite.Client.isForever then assert(modules.flightTimer.enabled) end
    assert(chat.windowX - chat.padding == menu.layoutX and menu.layoutY == bars.bar1Y)
    assert(chat.windowWidth + chat.padding * 2 == menu.layoutWidth, "chat and Micro Menu have different outside widths")
    assert(not chat.inputTop and chat.inputX == 0 and chat.inputWidth == 0 and chat.inputY == 0)
    assert(chat.allTimestamps and chat.timestampFormat == "%H:%M" and chat.fontSize == 12)
    assert(modules.tooltipVisibility.enabled and modules.tooltipVisibility.itemHeaderIcon)
    assert(modules.floatingCombatText.enabled == false and modules.selfCombatText.enabled == false)
    local sources = Suite.DataTextSourceKeys
    assert(sources[data.bar1Slot1] == "gold" and sources[data.bar1Slot2] == "durability"
        and sources[data.bar1Slot3] == "bags" and sources[data.bar1Slot4] == "fpsLatency")

    local old, repair = modules.buffReminders, Suite.SuiteProfiles.EnsureWayfarerBuffReminders
    local function OriginalRow()
        old.point, old.x, old.y, old.size, old.columns, old.spacing = 1, 0, 581, 72, 8, 12
        receipt.wayfarerRemindersRevision = nil
    end
    for key, custom in pairs({ x = 1, y = 100, point = 2, size = 40, spacing = 5, columns = 5,
        followCursor = true, anchorTarget = "external:player" }) do
        OriginalRow()
        local original = old[key]
        old[key] = custom
        assert(not repair() and old[key] == custom, "overwrote a custom reminder setting: " .. key)
        old[key] = original
    end
    OriginalRow()
    receipt.frameProfileName = "Other"
    assert(not repair() and old.y == 581)
    receipt.frameProfileName = "Wayfarer"
    assert(repair() and receipt.wayfarerRemindersRevision == 1)
    for _, key in ipairs({ "point", "x", "y", "size", "spacing", "columns" }) do
        assert(old[key] == reminder[key], "repaired and new reminder rows disagree: " .. key)
    end
    assert(not repair())
    local installed = MSUF_DB
    assert(Suite.Installer.Open(function() end))
    H.Click(window.wayfarer)
    H.RunTimers()
    ok, reason = Suite.Installer.Apply()
    assert(ok, reason)
    assert(MSUF_DB == installed and MSUF_GlobalDB.profiles["Wayfarer 2"] == nil)
    assert(Suite.DB.suite.modules.minimap.shape == 1)
    SlashCmdList.MSUFSUITEINSTALL("")
    H.Way(window, "full")
    H.Click(window.wayfarer)
    H.RunTimers()
    ok, reason = Suite.Installer.Apply()
    assert(ok, reason)
    assert(MSUF_ActiveProfile == "Wayfarer 2" and MSUF_GlobalDB.profiles.Wayfarer == installed)
    assert(Suite.DB.suite.modules.chat.separateHeader and MSUF_DB.player.healthColorMode == "CLASS")
    assert(#H.reported == 0, H.reported[1])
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
        local envelope = fixtures[text]
        if envelope then return Copy(envelope) end
    end)
    -- Core 8 loads shipped defaults through a separate decoder.
    if core.DecodeShippedCompactString then core.DecodeShippedCompactString = Public("MSUF_TryDecodeCompactString") end
    Public("MSUF_InitProfiles")()
    local ok, reason = Public("MSUF_Profiles_ImportIntoNewProfile")("Wayfarer import", client == "Forever" and "MSUF3:wayfarer-fit" or FRAME_COMPACT)
    assert(ok, reason)
    Public("MSUF_EnsureDB")()
    assert(env.MSUF_DB.general.UIScale.Enabled == false and env.MSUF_DB.general.globalUiScaleValue == nil)
    local config = core.UF.Config
    config.Refresh()
    local player, target = config.GetSpec("player"), config.GetSpec("target")
    assert(player.point == "TOPLEFT" and player.width == 218 and player.health.mode == "class")
    assert(target.point == "TOP" and target.width == 318 and target.health.mode == "class")
    local npcColor = Public("MSUF_UFCore_GetNPCReactionColorFast")
    local enemyR, enemyG, enemyB = npcColor("enemy")
    assert(enemyR == .72 and enemyG == .25 and enemyB == .22)
    local friendlyR, friendlyG = npcColor("friendly")
    assert(friendlyG > friendlyR)
    assert(player.portrait.side == "LEFT" and target.portrait.side == "RIGHT")
    assert(player.portrait.shape == "CIRCLE" and target.portrait.shape == "BLIZZARD")
    assert(target.portrait.blizzardElite and not target.portrait.dragonArtwork and target.portrait.dragonInInstances)
    assert(player.portrait.border.art == "RELIEF" and target.portrait.border.art == "RELIEF")
    assert(player.text.healthRight == "CURRENT" and target.text.healthLeft == "CURRENT")
    assert(target.text.directHealthLeftPoint == "BOTTOMLEFT" and target.text.directHealthLeftRelativePoint == "TOPLEFT")
    local hp = target.text
    assert(hp.directHealthLeftY >= 4, "target HP sits on the highlighted border")
    local nameLeft = (target.width - hp.directNameWidth) / 2 + hp.directNameX
    assert(nameLeft - hp.directHealthLeftX >= 70, "target name crowds the current HP")
    -- Even with a leader and raid marker, keep the top-left HP label free.
    local icons = target.status
    local combat, raid, leader = icons.combat, icons.raidMarker, icons.leader
    assert(combat.enabled and combat.anchor == "LEFT" and combat.x >= 18)
    assert(raid.anchor == "LEFT" and raid.x + raid.size <= -4)
    assert(leader.anchor == "LEFT" and leader.x + leader.size + 4 <= raid.x)
    assert(combat.y + combat.size / 2 < target.height / 2 + hp.directHealthLeftY)
    assert(icons.assist.anchor == leader.anchor and icons.assist.x == leader.x)
    local function FitsHealth(size, offset)
        local center = target.height / 2 + offset
        return center - size / 2 >= env.MSUF_DB.target.powerBarHeight + 2
            and center + size / 2 <= target.height - 2
    end
    assert(FitsHealth(combat.size, combat.y))
    if client == "Forever" then
        local threat = icons.threat
        assert(threat.enabled and threat.background and threat.anchor == "LEFT")
        -- The "100%" sample background extends 2 px sideways and 1 px vertically.
        assert(threat.x - 2 >= combat.x + combat.size + 4 and threat.y == combat.y)
        assert(FitsHealth(threat.size + 2, threat.y))
    end
    assert(player.power.enabled and not player.power.detached and target.power.enabled and not target.power.detached)
    local general = env.MSUF_DB.general
    assert(general.enablePlayerCastbar and general.castbarPlayerDetached
        and not general.castbarPlayerMatchWidth and general.castbarTargetMatchWidth == "unitframe")
    assert(general.castbarPlayerBarHeight == 22 and general.castbarPlayerIconSize == 22 and general.castbarSpellNameFontSize == 13)
    assert(general.castbarOutlineThickness == 2 and not general.castbarShowGlow and not general.castbarShowSpark
        and not general.castbarInterruptShake)
    local bars = env.MSUF_DB.bars
    assert(general.castbarPlayerBackend == "MSUF" and not general.castbarPlayerAnchorToUtility)
    assert(general.castbarPlayerOffsetX == 0 and general.castbarPlayerOffsetY == -171
        and general.castbarPlayerBarWidth == 196)
    assert(general.castbarTargetTextOffsetX >= 12 and general.castbarPlayerTimeOffsetX <= -10)
    assert(general.castbarTargetOffsetY + general.castbarTargetBarHeight < -target.height - 13,
        "target castbar overlaps the class resource row")
    local canvas = env.CreateFrame("Frame", nil, env.UIParent)
    canvas:SetSize(600, 200)
    local casts = core.GF.NewPreviewScene(canvas)
    casts:Activate()
    for _, test in ipairs({ { "player", general.castbarPlayerBarWidth, 8, -12 }, { "target", target.width, 16, -10 } }) do
        local unit, width, gutter, timeX = unpack(test)
        local view = casts:Castbar(unit, { width = width, sample = { name = "Heal", duration = 3, progress = .5 } })
        local bar = view:Frame()
        local point, relative, _, x = bar.castText:GetPoint(1)
        assert(bar.castText:GetText() == "Heal" and point == "LEFT" and relative == bar.statusBar and x == gutter)
        assert(select(4, bar.timeText:GetPoint(1)) == timeX)
        assert(gutter + bar.castText:GetWidth() + 44 <= bar.statusBar:GetWidth() + timeX,
            "spell label overran the timer's space")
    end
    casts:Deactivate()
    assert(general.enableBossCastbar and general.bossCastbarMatchWidth == "unitframe" and not general.bossCastbarDetached)
    local playerAuras = env.MSUF_DB.auras3.perUnit.player.layout
    local targetAuras = env.MSUF_DB.auras3.perUnit.target.layout
    assert(playerAuras.buffGroupIconSize == 22)
    assert(targetAuras.buffGroupOffsetY < general.castbarTargetOffsetY and targetAuras.debuffGroupOffsetY == targetAuras.buffGroupOffsetY)
    local db = env.MSUF_DB
    assert(db.player.frameBarShape == "SLANTED" and db.target.frameBarShape == "SLANTED")
    assert(db.bars.slantedCastbars and db.bars.slantedGroupFrames and db.boss.frameBarShape == "SLANTED")
    local surfaces = core.RoundedSurfaceKit
    surfaces.UpdateSlantedBarState()
    assert(db.auras3.shared.hideBlizzardBuffFrame and db.auras3.shared.hideBlizzardDebuffFrame)
    local auras = Public("MSUF_Auras3")
    local playerAuraConfig = auras.ResolveUnitFrameConfig("player", player)
    local targetAuraConfig = auras.ResolveUnitFrameConfig("target", target)
    assert(playerAuraConfig.lanes.buff.enabled and playerAuraConfig.lanes.debuff.enabled)
    assert(targetAuraConfig.lanes.buff.enabled and targetAuraConfig.lanes.debuff.enabled)
    assert(playerAuraConfig.sensors.dispelOverlay and playerAuraConfig.sensors.dispelOverlay.enabled,
        "the enabled player Dispel Overlay did not reach the aura runtime")
    local effects = targetAuraConfig.laneEffectsHostile or targetAuraConfig.laneEffects or targetAuraConfig.laneEffectsAssist
    assert(effects and effects.slots[1].frameEffect.type == "healthtint", "target debuff health tint did not compile")
    local firstBoss = config.GetSpec("boss1")
    if client == "Forever" then
        local focus = config.GetSpec("focus")
        assert(firstBoss.status.threat.enabled and firstBoss.status.threat.anchor == "RIGHT")
        assert(firstBoss.status.threat.x == -82 and firstBoss.text.directNameWidth == 40)
        assert(firstBoss.text.healthRight == "PERCENT")
        assert(focus.status.threat.anchor == "RIGHT" and focus.status.threat.x < -focus.width)
    end
    for index = 1, 5 do
        local unit = "boss" .. index
        local boss = config.GetSpec(unit)
        assert(boss.enabled and boss.point == "TOPRIGHT" and boss.width == 208 and boss.height == 26)
        assert(boss.x == -336 and boss.y == -176 - (index - 1) * 64 and boss.health.mode == "class")
        local lanes = auras.ResolveUnitFrameConfig(unit, boss).lanes
        local buff, debuff = lanes.buff, lanes.debuff
        assert(buff.enabled and buff.anchor == "TOPLEFT" and debuff.enabled and debuff.anchor == "TOPRIGHT")
        assert(buff.size == 14 and debuff.size == 14 and buff.max == 4 and debuff.max == 4)
        assert(buff.x + buff.width < boss.width + debuff.x - debuff.width, "boss aura lanes overlap")
        local castBottom = boss.height + core.Castbars.Pools.UNITFRAME_GAP + general.bossCastbarHeight
            - general.bossCastbarOffsetY
        assert(-buff.y > castBottom and debuff.y == buff.y)
        assert(-buff.y + buff.height < -db.boss.spacing and -debuff.y + debuff.height < -db.boss.spacing,
            "boss aura lane reaches the following frame")
    end
    local groups = core.GF
    groups.EnsureDB()
    for _, case in ipairs({ { "party", 4, 1, 186, 175 }, { "raid", 40, 8, 382, 261 },
        { "mythicraid", 20, 4, 382, 129 } }) do
        local kind, count, maxGroups, expectedWidth, expectedHeight = unpack(case)
        local conf = groups.GetConf(kind)
        assert(conf.enabled and conf.anchorToFrame == "UIParent" and conf.anchorPoint == "TOPLEFT")
        assert(conf.offsetX == 18 and conf.offsetY == -198 and conf.maxColumns == maxGroups)
        local _, _, width, height = groups.GetGridMetrics(kind, count, maxGroups)
        assert(width == expectedWidth and height == expectedHeight, kind .. " has the wrong runtime footprint")
        assert(conf.offsetX + width < 1024 + firstBoss.x - firstBoss.width and -conf.offsetY + height < 464)
        local limit = client == "Forever" and (kind == "party" and 12 or 7) or (kind == "party" and 0 or 8)
        assert(conf.nameNoEllipsis and conf.nameMaxChars == limit, kind.." name limit "..conf.nameMaxChars)
        assert(conf.showPlayer == (kind ~= "party") and conf.preserveRaidGroups == (kind ~= "party"))
        assert(conf.auras.buff.enabled and conf.auras.debuff.enabled and conf.auras.externals.enabled)
        local sample = { _msufIsGroupFrame = true, _msufGFKind = kind }
        assert(surfaces.RoundedFrameEnabled(sample) and surfaces.SurfaceMaskPath(sample):match("both_up%.png$"),
            "group renderer did not select the Wayfarer slant")
    end
    assert(db.player.texLayerEnabled and db.player.texLayerLevel < player.text.nameLayer)
    local plaquePath = core.TextureLayer.ResolveLayerTexture(db.player, "texLayer")
    assert(plaquePath:match("MSUF_Suite.*WayfarerPlaque%.tga$"))
    local sample = env.CreateFrame("Frame", nil, env.UIParent)
    sample:SetSize(player.width, player.height)
    sample.hpBar = env.CreateFrame("StatusBar", nil, sample)
    sample.hpBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    sample.hpBar:SetMinMaxValues(0, 100)
    sample.hpBar:SetValue(100)
    sample.targetPowerBar = env.CreateFrame("StatusBar", nil, sample)
    sample.MSUFUnitKey = "player"
    core.TextureLayer.PaintSample(sample, "player", 100, 100, "ROGUE")
    local plaque = sample._msufTexLayers[1]
    assert(plaque:IsShown() and plaque:GetWidth() == 188 and plaque:GetHeight() == 18,
        "the Core texture layer did not paint the name plaque")
    for _, unit in ipairs({ "player", "target" }) do
        sample.MSUFUnitKey = unit
        sample:SetSize(db[unit].width, db[unit].height)
        sample.hpBar:SetSize(db[unit].width, db[unit].height)
        core.TextureLayer.PaintSample(sample, unit, 100, 100, "ROGUE")
        local axis = unit == "player" and "RIGHT_UP" or "LEFT_DOWN"
        assert(db.player.resourceTenths and not db.target.resourceTenths)
        for _, bar in ipairs({sample.hpBar, sample.targetPowerBar}) do
            local grid = assert(bar._msufTenths)
            assert(grid:IsShown() and grid._axis == axis, unit .. " " .. tostring(grid._axis))
            assert(sample._msufRUF_MaskedTextures[grid])
        end
        local layer = assert(sample._msufTexLayers[2], "missing Wayfarer light sweep")
        assert(layer:IsShown() and layer.motion and layer.motion.style == "SWEEP")
        assert(layer.motion.group:IsPlaying() and layer.motion.region == sample.hpBar:GetStatusBarTexture())
        assert(layer.motion.reverse == (unit == "target"))
        assert(layer.motion.speed == (unit == "target" and .45 or .65))
        local previous, strength = core.UF.frames[unit], db[unit].texLayer2MotionStrength
        core.UF.frames[unit] = sample
        core.TextureLayer.SetHealthMotionFactor(.45)
        assert(math.abs(layer.tex:GetAlpha() - strength * .45) < .001 and layer.motion.group:IsPlaying())
        core.TextureLayer.ApplyToUnitFrame(sample)
        assert(math.abs(layer.tex:GetAlpha() - strength * .45) < .001)
        core.TextureLayer.SetHealthMotionFactor(1)
        assert(layer.tex:GetAlpha() == strength and layer.motion.group:IsPlaying())
        core.UF.frames[unit] = previous
        assert(core.TextureLayer.ResolveLayerTexture(db[unit], "texLayer2"):match("WayfarerClear%.tga$"))
    end
    if client == "Forever" then
        assert(core.SwingTimer.Get("main", "visibility") == "combat")
        assert(core.SwingTimer.Get("main", "height") == 12)
    end
    local slanted = core.RoundedSurface.ResolveSlantedMedia
    assert(slanted(nil, db.player):match("right_up%.png") and slanted(nil, db.target):match("left_down%.png"))
end
print("Wayfarer setup, preview geometry, profile imports and compiled frames passed on Retail and Forever.")
"""


def main():
    root = Path(sys.argv[1]).resolve()
    core = root / "MSUF_Suite/Core"
    factories = (
        ("RetailProfile.lua", "RetailProfileModule"),
        ("ForeverFactory.lua", "ForeverFactoryModule"),
        ("ModernDarkFactory.lua", "ModernDarkModule"),
        ("BlizzardFactory.lua", "BlizzardModule"),
        ("DarkRaidFactory.lua", "DarkRaidModule"),
        ("WayfarerFactory.lua", "WayfarerModule"),
        ("NexusFactory.lua", "NexusModule"),
        ("CenteredFactory.lua", "CenteredModule"),
        ("DeckFactory.lua", "DeckModule"),
        ("GlowFactory.lua", "GlowModule"),
        ("CinematicFactory.lua", "CinematicModule"),
        ("YuluFactory.lua", "YuluModule"),
        ("ShaFactory.lua", "ShaModule"),
    )
    fixtures = {}
    for file, name in factories:
        compact = literal(factory_file(root, file), f"Suite.{name}Compact")
        fixtures[compact[7:]] = decode(compact, "MSUFM1:MSUF3:")
        if name == "WayfarerModule":
            assert b"actionBarKeys" not in fixtures[compact[7:]]
    frames = literal(factory_file(root, "WayfarerFactory.lua"), "Suite.WayfarerFramesCompact")
    fixtures[frames] = decode(frames, "MSUF3:")
    for payload in (fixtures[frames][b"payload"], fixtures[frames][b"msuf6"][b"payload"]):
        for unit, strength in ((b"player", .20), (b"target", .15)):
            row = payload[unit]
            assert row[b"healthTenths"] and row[b"powerTenths"]
            assert bool(row.get(b"resourceTenths")) == (unit == b"player")
            assert row[b"texLayer2Enabled"] and row[b"texLayer2Motion"] == b"SWEEP"
            assert row[b"texLayer2MotionStrength"] == strength and row[b"texLayer2MotionClip"]
            assert row[b"texLayer2Visibility"] == b"ALWAYS" and row[b"texLayer2RoundedClip"]
        assert not payload[b"focus"].get(b"texLayer2Motion")
        general = payload[b"general"]
        assert general[b"UIScale"][b"Enabled"] is False
        assert general[b"globalUiScalePreset"] == b"auto" and b"globalUiScaleValue" not in general
        assert b"screenPositionHeight" not in payload[b"player"]
    skin = literal(factory_file(root, "WayfarerFactory.lua"), "Suite.WayfarerSkinCompact")
    fixtures[skin] = decode(skin, "MSKIN1:")
    host = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root.parent / "MidnightSimpleUnitFrames-7.0"
    defaults = host / "MidnightSimpleUnitFrames/State/Defaults"
    for file, key in (
        ("MSUF_Defaults_FactoryData.lua", "MSUF_FACTORY_DEFAULT_PROFILE_COMPACT"),
        ("MSUF_Defaults_ForeverFactory.lua", "MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT"),
    ):
        compact = literal(defaults / file, f"MSUF.{key}")
        fixtures[compact] = decode(compact, "MSUF3:")
    script = CHECK.replace("FIXTURES", lua_literal(fixtures), 1).replace("FRAME_COMPACT", lua_literal(frames), 1)
    return subprocess.run([LUA, "-", str(root), str(host)], input=script, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
