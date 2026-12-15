"""Compile the Sha frame preset through the real host importer on both clients."""
from pathlib import Path
import subprocess
import sys

from suite_factory_profile_smoke import LUA, lua_literal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_forever_factory_preview import decode
from build_modern_dark_factory import literal, PRESETS


CHECK = r"""
local host, root = arg[1], arg[2]
local World = dofile(host .. "/tools/tests/client_world.lua")
for _,client in ipairs({"Mainline", "Forever"}) do
    local fixtures = FIXTURES
    local world = World.New(host, client)
    local env = world.env
    if client == "Mainline" then
        env.GetBuildInfo = function() return "12.2.0", "71371", "2026-12-10", 120200 end
    end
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
    local menu = world.options.MSUF2 or core.MSUF2
    local found = false
    for _, option in ipairs(menu.ClassPowerPageParts.CLASS_POWER_TEXT_MODE_VALUES) do
        if option.value == "STAGGER_PERCENT" then found = true end
    end
    assert(found == (client == "Mainline"), "wrong Stagger percentage client gate")
    local function Public(name)
        return core[name] or (core.PublicGlobals and core.PublicGlobals[name]) or env[name]
    end
    core.ExportPublic("MSUF_TryDecodeCompactString", function(text) return fixtures[text] end)
    if core.DecodeShippedCompactString then core.DecodeShippedCompactString = Public("MSUF_TryDecodeCompactString") end
    Public("MSUF_InitProfiles")()
    local ok, why = Public("MSUF_Profiles_ImportIntoNewProfile")("Sha Season 1", "MSUF3:sha")
    assert(ok, why)
    Public("MSUF_EnsureDB")()
    local db, config = env.MSUF_DB, core.UF.Config
    config.Refresh()
    local p, t = config.GetSpec("player"), config.GetSpec("target")
    assert(p.width==279 and p.height==34 and not p.portrait.enabled and not t.portrait.enabled)
    assert(p.text.healthRight=="CURRENT" and t.text.healthRight=="CURRENT")
    assert(p.power.height==7 and p.power.embed and not p.status.leader.enabled and not p.status.raidMarker.enabled)
    assert(p.power.enabled and not p.power.detached and not db.player.showName and db.target.showName)
    assert(db.bars.classPowerWidthMode=="player" and db.bars.classPowerShowText and db.bars.showStagger)
    assert(db.bars.classPowerTextMode=="STAGGER_PERCENT" and db.bars.classPowerTextAlign=="RIGHT")
    assert(db.player.absorbAnchorMode==3 and db.target.absorbAnchorMode==3)
    assert(not db.auras3.perUnit.player.layoutShared.showBuffs and not db.auras3.perUnit.player.layoutShared.showDebuffs)
    assert(db.general.fontKey:match("Expressway Bold%.ttf$") and db.general.castbarPlayerBarWidth==p.width)
    assert(config.GetSpec("targettarget").portrait.enabled and not config.GetSpec("pet").portrait.enabled)
    print("Sha profile, " .. client .. " import and compiled player/target settings passed")
end
"""


def main():
    root = Path(sys.argv[1]).resolve()
    host = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root.parent / "MidnightSimpleUnitFrames-7.0"
    frames = literal(PRESETS / "ShaFactory.lua", "Suite.ShaFramesCompact")
    fixtures = {"MSUF3:sha": decode(frames, "MSUF3:")}
    defaults = host / "MidnightSimpleUnitFrames/State/Defaults"
    for name, key in (("FactoryData", "FACTORY"), ("ForeverFactory", "FOREVER_FACTORY")):
        compact = literal(defaults / f"MSUF_Defaults_{name}.lua", f"MSUF.MSUF_{key}_DEFAULT_PROFILE_COMPACT")
        fixtures[compact] = decode(compact, "MSUF3:")
    script = CHECK.replace("FIXTURES", lua_literal(fixtures), 1)
    return subprocess.run([LUA, "-", str(host), str(root)], input=script, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
