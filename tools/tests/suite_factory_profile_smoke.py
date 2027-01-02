"""New profiles from the bundled factories start at the current migration revision.

Each factory string (RetailFactory.lua, ForeverFactory.lua) is decoded as the
client decodes it (base64, raw deflate, CBOR) and handed to the real Suite
core through MSUF's codec entry point; the profile comes from the real
Database.CreateFactoryProfile (first install, new profile, reset) and from
ProfileIO.PrepareProfile (the installer's factory). The data carries the
current suite.revision, so no migration step for older profiles runs on it:
the values those steps supplied are part of the data, Bags start with the
catalog's view (not Blizzard's grid) and the Damage Meter with the catalog's
refresh rate (1.5 seconds, the owner's 2026-10-03 decision).
Usage: python suite_factory_profile_smoke.py <suite root>
"""

import base64
import os
import re
import subprocess
import sys
import zlib
from pathlib import Path

import cbor2

LUA = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
PREFIX = "MSUFM1:MSUF3:"

HARNESS = r"""
local root, client, factory = arg[1], arg[2], arg[3]
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Suite, reported = {}, {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
if client == "forever" then GameEvent = { RegisterCamelotEvents = function() end } end
SlashCmdList = {}
InCombatLockdown = function() return false end
UnitGUID = function() return "Player-Test" end
Minimap = { SetMaskTexture = function() end }
CreateFrame = function()
    return { SetScript = function() end, RegisterEvent = function() end, UnregisterEvent = function() end,
        UnregisterAllEvents = function() end }
end
C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end,
    GetAddOnEnableState = function() return 0 end }
local envelope = ENVELOPE
local decodes = 0
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end
-- MSUF's codec: the decoded factory, a fresh copy per call like the client's.
MSUF_EncodeCompactTable = function() return "MSUF3:" end
MSUF_TryDecodeCompactString = function(text)
    assert(text:sub(1, 6) == "MSUF3:", "the factory is not an MSUF3 string")
    decodes = decodes + 1
    return Copy(envelope)
end
Support.Load(root, "MSUF_Suite", Suite, arg[4] or "Core/ProfileIO.lua")
Suite.Suite.RGB = Suite.RGB
_G.MSUFSuite = Suite
assert(Suite.Client.isForever == (client == "forever"), "the client flavor is wrong")
local S, defaults = Suite.Suite, Suite.Defaults.suite.modules
local data = envelope.profile.suite
assert(data.revision == S.MigrationRevision, factory .. " is stamped with revision " .. tostring(data.revision)
    .. ", the current one is " .. S.MigrationRevision)
-- Check the encoded values before normalization can supply missing defaults.
local rawZoom = data.modules.cooldownManager
assert(rawZoom.globalZoom == 8 and rawZoom.ess_zoom == Suite.CDM.INHERIT_ZOOM,
    factory .. " still contains legacy per-bar defaults")
for key in pairs(data) do
    assert(not tostring(key):find("Revision$"), factory .. " still carries the legacy migration flag " .. tostring(key))
end
local function Check(profile, how)
    local m = profile.suite.modules
    for id, config in pairs(m) do
        for key, rule in pairs(Suite.SuiteCatalog[id].rules) do
            if rule.font then assert(not config[key] or config[key] == "", how .. ": fixed face " .. id .. "." .. key) end
        end
    end
    local shared = profile.nameplateShared
    assert(not (shared and shared.nameplates and (shared.nameplates.fontKey or shared.nameplates.fontOverride)),
    how .. ": fixed nameplate face")
    assert(m.xpBar.enabled and m.xpBar.hideBlizzard and m.xpBar.hideBlizzardTracking, how .. ": Blizzard progress strip visible")
    assert(m.cooldownManager.specPositions == true, how .. ": cooldown layouts do not save automatically")
    local cdm = m.cooldownManager
    assert(cdm.globalZoom == 8 and cdm.globalScale == 100 and cdm.assistIconZoom == Suite.CDM.INHERIT_ZOOM,
        how .. ": unexpected global cooldown sizing")
    for _, slot in ipairs(Suite.CDM.SLOTS) do
        local key = Suite.CDM.KEYS[slot.key].zoom
        local expected = factory == "RetailFactory.lua" and slot.key == "buf" and 10 or Suite.CDM.INHERIT_ZOOM
        assert(cdm[key] == expected, how .. ": unexpected factory override " .. key)
    end
    assert(m.nameplates.enemyTargetClassResource == false and m.nameplates.neutralTargetClassResource == false,
        how .. ": a factory without an Enemy edit enabled class resources")
    assert(profile.suite.revision == S.MigrationRevision, how .. ": the profile revision is not current")
    assert(m.bags.inventoryView == defaults.bags.inventoryView, how .. ": Bags start with view "
        .. tostring(m.bags.inventoryView) .. ", the catalog's is " .. tostring(defaults.bags.inventoryView))
    assert(m.damageMeter.refreshRate == 1.5 and defaults.damageMeter.refreshRate == 1.5,
        how .. ": the Damage Meter refreshes every " .. tostring(m.damageMeter.refreshRate) .. " s")
    assert(m.actionbars.bar1X == 0 and m.actionbars.bar2X == 0,
        how .. ": the main action bars are off center")
    if client == "forever" then
        assert(m.buffReminders.classMageArmor == true and m.buffReminders.classInnerFire == true,
            how .. ": Forever armor reminders are not enabled by default")
    end
    if factory == "ForeverFactory.lua" then
        assert(m.buffReminders.enabled == true and m.buffReminders.classMageArmor == true
            and m.buffReminders.classInnerFire == true, how .. ": Forever preset armor switches are not on")
        local map, text, tracker, meter = m.minimap, m.dataTexts, m.objectives, m.damageMeter
        assert(map.stylePreset == 10 and map.styleTexture == 7 and map.styleScale == 130,
            how .. ": the Antique Map factory was overwritten by the global look")
        assert(text.bar1Width == meter.w1Width and tracker.width == meter.w1Width
            and text.bar1X == meter.w1X and tracker.x == meter.w1X,
            how .. ": the right-hand information column is not aligned")
        for slot = 1, 6 do
            assert(text["bar1Slot" .. slot] ~= 5, how .. ": the DataText duplicates the Minimap clock")
        end
        assert(map.infoClock == true, how .. ": the remaining Minimap clock disappeared")
    end
    -- What the steps for older profiles supplied is part of the data.
    local o = m.objectives
    assert(o.enabled and o.showRaid and not o.hideInRaid and not o.hideDuringBoss and not o.nativeOutsideRaids,
        how .. ": the default tracker does not show raid encounters")
    assert(o.titleSize == 18 and o.sectionSize == 14 and o.entrySize == 15 and o.objectiveSize == 13,
        how .. ": the tracker text sizes changed")
    assert(m.xpBar.point == 2 and m.xpBar.x == 0 and m.xpBar.y == -24, how .. ": the XP bar moved")
    assert(m.announcements.subtitleSize == 16, how .. ": the announcement subtitle size changed")
    assert(m.dataTexts.bar1Point == (factory == "ForeverFactory.lua" and 3 or 8), how .. ": the first DataText bar moved")
    assert(m.lootContainers.skipWarbound == true, how .. ": Warbound containers are opened")
    assert(m.nameplates.friendlyGroupOnly == nil, how .. ": the retired friendly plate switch came back")
end
assert(Suite.Database.Initialize(nil), "no database")
local created = Suite.Database.CreateFactoryProfile()
Check(created, "CreateFactoryProfile")
local xp = created.suite.modules.xpBar
assert(xp.look == 4 and xp.displayStyle == 4 and xp.separateTextColor and xp.showRested)
assert(xp.xpTextFormat == 2 and xp.percentTextFormat == 3 and not xp.showSegments)
assert(not xp.showSession and not xp.showETA and not xp.showRate and not xp.showLevelTime)
assert(created.suite.globalLook == "cleanModern" and created.suite.modules.chat.look == 5,
    "the factory profile was not styled Clean Modern")
Check(Suite.DB, "the first profile")
local compact = factory == "ForeverFactory.lua" and Suite.ForeverFactoryModuleCompact or Suite.RetailFactoryModuleCompact
Check(assert(Suite.ProfileIO.PrepareProfile(compact, false)), "the installer's factory")
assert(decodes >= 3, "the factory string was not decoded")
local codec = MSUF_TryDecodeCompactString
MSUF_TryDecodeCompactString = nil
local fallback = Suite.Database.CreateFactoryProfile().suite.modules.objectives
MSUF_TryDecodeCompactString = codec
assert(fallback.enabled and fallback.showRaid and not fallback.hideInRaid and not fallback.hideDuringBoss,
    "the factory without a host codec lost raid encounters")
-- Existing released profiles lack the new keys. Normalization supplies them,
-- preserves the module state and never turns other class reminders on.
local old = { suite = { schema = 1, revision = S.MigrationRevision,
    modules = { buffReminders = { enabled = true, classReminders = false } } } }
S.Normalize(old)
local reminders = old.suite.modules.buffReminders
assert(reminders.enabled and reminders.classReminders == false, "normalization changed an existing master switch")
assert(reminders.classMageArmor == (client == "forever") and reminders.classInnerFire == (client == "forever"),
    "existing profile did not receive the client defaults")
reminders.classMageArmor, reminders.classInnerFire, reminders.enabled = false, false, false
S.Normalize(old)
assert(not reminders.classMageArmor and not reminders.classInnerFire and not reminders.enabled,
    "normalization overwrote an explicit opt-out")
-- Each client's real preset selection, including both editions of Pre-Midnight.
local setups, frameSets = SETUPS, FRAMESETS
local function Apart(a, b)
    return not a or not b or a.x + a.width <= b.x or b.x + b.width <= a.x
        or a.y + a.height <= b.y or b.y + b.height <= a.y
end
local function CheckRaid(scene, frames, m, context)
    local g, units = frames.general, frames.auras3.perUnit
    local map, a = scene.minimap, m.playerAuras
    local blocks = {}
    local function Reserve(name, rect)
        assert(rect and rect.x >= 0 and rect.y >= 0 and rect.x + rect.width <= scene.width
            and rect.y + rect.height <= scene.height, context .. " outside viewport: " .. name)
        for key, old in pairs(blocks) do
            assert(Apart(old, rect), context .. " " .. name .. " overlaps " .. key)
        end
        blocks[name] = rect
    end
    assert(frames.arena.anchorToUnitframe == "FREE", context .. " arena follows target into the meters")
    Reserve("40-player raid", scene.raid)
    for _, key in ipairs({ "minimap", "quests", "w1", "w2", "w3", "actions", "target", "targetCast",
        "focus", "trackedBuffs", "buffReminders" }) do
        if scene[key] then Reserve(key, scene[key]) end
    end
    for _, p in ipairs({ "infoClock", "infoFPS", "infoLatency" }) do
        local c = m.minimap
        assert(c[p .. "Anchor"] == Suite.MinimapTextAnchor.BELOW, context .. " text on terrain")
        Reserve(p, { x = map.x + (map.width - c[p .. "Width"]) / 2 + c[p .. "X"], width = c[p .. "Width"],
            y = map.y + map.height - c[p .. "Y"] + c.borderSize, height = c[p .. "Size"] + 8 })
    end
    for _, kind in ipairs({ "buff", "debuff" }) do
        local buff = kind == "buff"
        local w, h = buff and a.iconWidth or a.debuffIconWidth, buff and a.iconHeight or a.debuffIconHeight
        local width = a.perRow * (w + a.spacing) - a.spacing
        Reserve(kind, { x = scene.width + a.x - width + (buff and -15 or a.debuffX), width = width,
            y = -a.y + (buff and 0 or a.debuffOffset), height = math.ceil((buff and 40 or 16) / a.perRow) * (h + a.rowSpacing) - a.rowSpacing })
        local target, lane = scene.target, units.target.layout
        local size, gap = lane[kind .. "GroupIconSize"], lane[kind .. "Spacing"]
        width = (buff and 8 or 4) * (size + gap) - gap
        Reserve("target " .. kind, { x = target.x + (buff and 0 or target.width - width), width = width,
            y = target.y - lane[kind .. "GroupOffsetY"], height = math.ceil(size) })
    end
    for _, key in ipairs({ "arena", "boss" }) do
        local bar = frames[key]
        assert(bar.point == "TOPRIGHT" and bar.relativePoint == "TOPRIGHT" and bar.anchorFrameName == "UIParent")
        local left = scene.width + bar.offsetX - bar.width
        for i = 1, (key == "arena" and client == "retail") and 3 or 5 do
            local unit = key .. i
            local top = -bar.offsetY - (i - 1) * bar.spacing
            Reserve(unit, { x = left, y = top, width = bar.width, height = bar.height })
            if key == "arena" then
                Reserve(unit .. " trinket", { x = left + bar.width + bar.trinketOffsetX, y = top,
                    width = bar.trinketSize, height = bar.trinketSize })
            end
            Reserve(unit .. " cast", { x = left + g[key .. "CastbarOffsetX"], width = g[key .. "CastbarWidth"],
                y = top + bar.height + 3 - g[key .. "CastbarOffsetY"], height = g[key .. "CastbarHeight"] })
            local row, shared = units[unit].layout, units[unit].layoutShared
            assert(shared.maxBuffs == 4 and shared.maxDebuffs == 4)
            for _, kind in ipairs({ "buff", "debuff" }) do
                local size = row[kind .. "GroupIconSize"]
                local width = 4 * size + 3 * row[kind .. "Spacing"]
                local x = row[kind .. "Anchor"] == "TOPRIGHT" and left + bar.width - width or left
                Reserve(unit .. kind, { x = x + row[kind .. "GroupOffsetX"], y = top - row[kind .. "GroupOffsetY"],
                    width = width, height = size })
            end
        end
    end
end
local function CheckAnchors(layout, profile, source)
    local model = Suite.InstallerPreviewModel
    for _, size in ipairs({ {890,668}, {1024/1.15,768/1.15}, {1024,720}, {1280,720}, {1280,800},
        {1366,768}, {1920,1080}, {2560,1440}, {3440,1440} }) do
        local context = client .. " " .. layout .. " " .. size[1] .. "x" .. size[2]
        local view = { width = size[1], height = size[2], useRaidEssentials = true, raid = 40 }
        local scene, f, m = model.Build(profile, source, layout, nil, view)
        if layout == "deck" then
            local off = model.Build(profile, source, layout, { minimap = false }, view)
            assert(scene.minimap and not off.minimap and scene.playerAuras.y == 12, context)
            for _, key in ipairs({ "playerAuras", "playerDebuffs" }) do
                assert(scene[key].x == off[key].x and scene[key].y == off[key].y, context .. " moved " .. key)
            end
        end
        if layout == "modernDark" then
            local standalone, fitted = model.Build(profile, frameSets.modernDarkUnit, layout, nil, view)
            assert(fitted.pet.anchorToUnitframe == "FREE" and fitted.targettarget.anchorToUnitframe == "FREE")
            assert(math.abs(standalone.pet.y - standalone.player.y - standalone.player.height - 68) < .01, context)
        end
        if layout == "preMidnight" then
            CheckRaid(scene, f, m, context)
            local group = model.Build(profile, source, layout, nil, { width = size[1], height = size[2], useRaidEssentials = true })
            for index = 1, 4 do
                local member = assert(group["party" .. index], context)
                assert(member.x >= 0 and member.x + member.width <= group.width and member.y >= 0
                    and member.y + member.height <= group.height, context .. " party outside viewport")
            end
            local plain = Copy(profile.suite.modules.cooldownManager)
            Suite.InstallerProfiles.PrepareCooldowns(plain, layout, false, false)
            assert(not plain.c3_on and plain.listsData == "" and plain.spellsData == "", context .. " preset DoTs")
            assert(f.player.anchorFrameName == "EssentialCooldownViewer" and f.general.castbarPlayerAnchorToUtility)
            assert(f.gameplay.combatTimerAnchor == "none" and scene.combatTime)
            assert(source.arena.anchorToUnitframe == "target" and source.gf_party.anchorToFrame == "MSUF_player")
            if size[1] == 1920 then
                local fresh = Suite.InstallerProfiles.FitNewProfile(source)
                assert(fresh.arena.offsetX == f.arena.offsetX and fresh.boss.offsetX == f.boss.offsetX)
                assert(fresh.gf_party.anchorToFrame == "UIParent" and fresh.focus.anchorToUnitframe == "FREE")
            end
        end
        for _, name in ipairs({ "arena", "boss", "pet", "focus", "targettarget", "focustarget", "pettarget" }) do
            local unit = f[name]
            if unit then assert(unit.anchorToUnitframe ~= "target" and unit.anchorToUnitframe ~= "player", context .. " " .. name) end
        end
        for _, name in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
            assert(not f[name] or f[name].anchorToFrame ~= "MSUF_player", context .. " " .. name)
        end
        assert(m.playerAuras.anchorToScreen and not m.objectives.dockBelowMinimap and not m.dataTexts.bar1MinimapDock, context)
        assert(m.actionTracker.anchorTarget ~= 2 and m.battleRes.anchorTarget ~= 2, context)
        for i = 2, m.damageMeter.windowCount do assert(m.damageMeter["w" .. i .. "AnchorWindow"] == 1, context) end
        for _, key in ipairs({ "pet", "targettarget" }) do
            local unit, parent = source[key], key == "pet" and scene.player or scene.target
            local child = scene[key]
            if unit and unit.enabled and parent and (unit.anchorToUnitframe == "player" or unit.anchorToUnitframe == "target") then
                assert(child and child.config.anchorFrameName == "UIParent", context .. " lost " .. key)
                if layout == "preMidnight" or layout == "modernDark" then
                    assert(math.abs(child.y - parent.y - parent.height + unit.offsetY) < .01, context .. " shifted " .. key)
                end
            end
        end
    end
end
local function CheckCooldowns(layout, profile, frames)
    local P, guide = Suite.InstallerProfiles, setups.preMidnight.profile.suite.modules.cooldownManager
    local original = profile.suite.modules.cooldownManager
    local function Factory(key) return setups[key].profile end
    for _, size in ipairs({ { 1024, 720 }, { 1280, 800 }, { 1920, 1080 }, { 2560, 1440 }, { 3440, 1440 } }) do
        local context = client .. " " .. layout .. " " .. size[1] .. "x" .. size[2]
        local view = { width = size[1], height = size[2], useRaidEssentials = true }
        local sample, _, fitted = Suite.InstallerPreviewModel.Build(profile, frames, layout, nil, view)
        local modules = Copy(profile.suite.modules)
        local cd = modules.cooldownManager
        P.PrepareCooldowns(cd, layout, false, true, Factory)
        Suite.Presets.ApplyLayout(modules, { layout = layout, width = size[1], height = size[2] })
        assert(cd.enabled and cd.raidEssentials and cd.ess_on and cd.uti_on and cd.buf_on and cd.def_on and cd.ext_on, context)
        assert(cd.c3_on and cd.listsData == guide.listsData and cd.spellsData == guide.spellsData
            and cd.c3_keepSlots == guide.c3_keepSlots and cd.c3_kind == guide.c3_kind, context .. " lost target DoTs")
        assert(cd.def_anchor == Suite.CDM.ANCHOR.FREE + Suite.CDM.SLOT_INDEX.ess and cd.ext_anchor == cd.def_anchor, context)
        for _, key in ipairs({ "ess_size", "ess_y", "ess_overflow", "uti_gap", "uti_size", "buf_gap",
            "def_anchor", "def_x", "def_y", "ext_anchor", "ext_x", "ext_y" }) do
            assert(cd[key] == fitted.cooldownManager[key], context .. " changed " .. key .. " after preview")
        end
        for _, name in ipairs({ "cooldowns", "utilityCooldowns", "trackedBuffs", "defensiveCooldowns", "externalCooldowns" }) do
            local row = assert(sample[name], context .. " missing " .. name)
            assert(row.x >= 0 and row.x + row.width <= size[1] and row.y >= 0 and row.y + row.height <= size[2],
                context .. " " .. name .. " outside viewport")
            for _, other in ipairs({ "player", "target", "resource", "playerPower", "playerCast", "targetCast",
                "bar1", "bar2", "experience", "cooldowns", "utilityCooldowns", "trackedBuffs", "defensiveCooldowns",
                "externalCooldowns" }) do
                assert(other == name or Apart(row, sample[other]), context .. " " .. name .. " overlaps " .. other)
            end
        end
    end
    assert(not original.c3_on and not original.def_on, layout .. " changed the source preset")
end
if next(setups) then
    UIParent = { GetEffectiveScale = function() return 1 end, GetWidth = function() return 1920 end, GetHeight = function() return 1080 end }
    GetPhysicalScreenSize = function() return 1920, 1080 end
    assert(Support.LoadPresetsAddon(root, "MSUF_Suite_Presets"))
    for layout, decoded in pairs(setups) do
        local text = assert(Suite.Presets.Layout(layout, "Module"))
        local name = layout == "preMidnight" and Suite.Client.isForever and "PreMidnightForever" or layout:gsub("^%l", string.upper)
        assert(text == Suite[name .. "ModuleCompact"], layout .. ": wrong preset for this client")
        MSUF_TryDecodeCompactString = function(key) if text == "MSUFM1:" .. key then return Copy(decoded) end end
        local profile = Suite.Presets.SetupProfile(assert(Suite.ProfileIO.PrepareProfile(text, false)), layout)
        local frames = assert(frameSets[layout], layout)
        CheckAnchors(layout, profile, frames)
        if layout == "nexus" or layout == "centered" or layout == "glow" or layout == "cinematic" then
            CheckCooldowns(layout, profile, frames)
        end
        local xp = profile.suite.modules.xpBar
        assert(xp.enabled and xp.hideBlizzard and xp.hideBlizzardTracking, layout .. ": Blizzard progress strip visible on install")
        for _, width in ipairs({ 1920, false }) do
            Suite.DB.suite.resetPreset = { layout = layout, width = width or nil, height = width and 1080 or nil }
            local defaults, selected = Suite.Presets.PageDefaults()
            xp = defaults.xpBar
            assert(selected == layout and xp.hideBlizzard and xp.hideBlizzardTracking, layout .. ": page reset lost the switches")
        end
    end
end
assert(#reported == 0, "a call raised: " .. tostring(reported[1]))
print(factory .. " on " .. client .. ": revision " .. data.revision .. ", Bags view "
    .. tostring(created.suite.modules.bags.inventoryView) .. ", Damage Meter "
    .. created.suite.modules.damageMeter.refreshRate .. " s")
"""


def lua_literal(value):
    if isinstance(value, bytes):
        return '"' + "".join("\\%d" % b for b in value) + '"'
    if isinstance(value, str):
        return lua_literal(value.encode("utf-8"))
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, list):
        return "{" + ",".join(lua_literal(item) for item in value) + "}"
    if isinstance(value, dict):
        return "{" + ",".join("[" + lua_literal(k) + "]=" + lua_literal(v) for k, v in value.items()) + "}"
    raise TypeError(type(value))


def envelope(path, name):
    source = path.read_text(encoding="utf-8")
    match = re.search(name + r" = \[\[(.*?)\]\]", source, re.S)
    assert match and match.group(1).startswith(PREFIX), name + " missing"
    return cbor2.loads(zlib.decompress(base64.b64decode(match.group(1)[len(PREFIX):]), -15))


def check_setups(root, frame_sets):
    setups = {}
    layouts = (root / "MSUF_Suite_Presets").glob("*Factory.lua")
    defaults = (root / "MSUF_Suite/Core").glob("PreMidnight*Defaults.lua")
    for file in (*layouts, *defaults):
        source = file.read_text(encoding="utf-8")
        for part in re.split(r"(?m)^Suite\.", source)[1:]:
            name = part.split(" =", 1)[0]
            text = "".join(re.findall(r"\[\[(.*?)\]\]", part, re.S))
            data = cbor2.loads(zlib.decompress(base64.b64decode(text.split(":")[-1]), -15))
            if name.endswith("FramesCompact"):
                layout = name.removesuffix("FramesCompact")
                frame_sets[layout[0].lower() + layout[1:]] = data.get(b"msuf6", data)[b"payload"]
                for frames in (data, data.get(b"msuf6", {})):
                    if not frames:
                        continue
                    payload = frames[b"payload"]
                    assert payload[b"general"][b"fontKey"] and payload[b"general"][b"menuFontKey"] == b"GLOBAL", name
                    general = payload[b"general"]
                    for key, value in general.items():
                        if key.endswith((b"SpellNameFont", b"TimeFont", b"TargetNameFont")):
                            assert value == b"GLOBAL", (name, key)
                    for unit, config in payload.items():
                        if unit != b"general" and isinstance(config, dict):
                            assert not config.get(b"fontKey"), (name, unit)
            elif name.endswith("ModuleCompact"):
                layout = name.removesuffix("ModuleCompact")
                setups[layout[0].lower() + layout[1:]] = data
                profile = data[b"profile"]
                meter = profile[b"suite"][b"modules"].get(b"damageMeter", {})
                assert abs(meter.get(b"refreshRate", 1.5) - 1.5) < 1e-5, (name, "refreshRate", meter.get(b"refreshRate"))
                tracker = profile[b"suite"][b"modules"][b"objectives"]
                assert tracker[b"enabled"] and tracker[b"showRaid"], (name, "missing raid view")
                assert not tracker.get(b"hideInRaid") and not tracker.get(b"hideDuringBoss"), name
                assert bool(tracker.get(b"nativeOutsideRaids")) == (name == "BlizzardModuleCompact"), name
                for module, config in profile[b"suite"][b"modules"].items():
                    for key, value in config.items():
                        if isinstance(value, bytes) and (key.lower().endswith(b"font") or key.startswith(b"bubbleFont")):
                            assert not value, (name, module, key)
                shared = profile.get(b"nameplateShared", {})
                if b"nameplates" in shared:
                    assert shared[b"nameplates"].get(b"fontOverride") is False, name
                    assert b"fontKey" not in shared[b"nameplates"] and b"nameplates.fontKey" in shared[b"clear"], name
            elif name.endswith("SkinCompact"):
                assert data[b"payload"][b"typography"][b"followMSUF"], name
    return setups


def main():
    root = Path(sys.argv[1])
    frame_sets = {}
    setups = check_setups(root, frame_sets)
    # ModernDarkUnit is a Core-only variant, without a Suite module set.
    assert frame_sets.keys() == setups.keys() | {"modernDarkUnit"}
    assert len(setups) >= 13
    pre_midnight = setups.pop("preMidnightForever")
    forever = dict(setups, preMidnight=pre_midnight)
    core = root / "MSUF_Suite" / "Core"
    # The Forever factory also installs on Retail (the installer's Forever choice).
    for file, name, client in (("RetailFactory.lua", "RetailFactoryModuleCompact", "retail"),
                               ("ForeverFactory.lua", "ForeverFactoryModuleCompact", "forever"),
                               ("ForeverFactory.lua", "ForeverFactoryModuleCompact", "retail")):
        script = HARNESS.replace("ENVELOPE", lua_literal(envelope(core / file, name)), 1)
        selected = forever if client == "forever" else setups if file == "RetailFactory.lua" else {}
        script = script.replace("SETUPS", lua_literal(selected), 1)
        frames = {key: frame_sets["preMidnightForever" if key == "preMidnight" and client == "forever" else key]
                  for key in selected}
        if selected:
            frames["modernDarkUnit"] = frame_sets["modernDarkUnit"]
        script = script.replace("FRAMESETS", lua_literal(frames), 1)
        run = subprocess.run([LUA, "-", str(root), client, file, "Core/InstallerPreviewModel.lua"],
                             input=script, capture_output=True, text=True, errors="replace", cwd=root)
        output = (run.stdout + run.stderr).strip()
        if run.returncode:
            raise SystemExit(output)
        print(output)


if __name__ == "__main__":
    main()
