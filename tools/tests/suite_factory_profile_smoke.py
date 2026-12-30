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
local setups = SETUPS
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


def check_setups(root):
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
    setups = check_setups(root)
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
        run = subprocess.run([LUA, "-", str(root), client, file, "Core/InstallerPreviewModel.lua"],
                             input=script, capture_output=True, text=True, errors="replace", cwd=root)
        output = (run.stdout + run.stderr).strip()
        if run.returncode:
            raise SystemExit(output)
        print(output)


if __name__ == "__main__":
    main()
