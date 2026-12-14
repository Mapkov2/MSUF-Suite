"""Compile the Yulu frame preset through the real host importer on both clients."""
from pathlib import Path
import subprocess
import sys

from suite_factory_profile_smoke import LUA, lua_literal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_yulu_factory as yulu
from build_forever_factory_preview import decode
from build_modern_dark_factory import literal, PRESETS


CHECK = r"""
local host = arg[1]
local World = dofile(host .. "/tools/tests/client_world.lua")
for _,client in ipairs({"Mainline", "Forever"}) do
    local fixtures = FIXTURES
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
    core.ExportPublic("MSUF_TryDecodeCompactString", function(text) return fixtures[text] end)
    if core.DecodeShippedCompactString then core.DecodeShippedCompactString = Public("MSUF_TryDecodeCompactString") end
    Public("MSUF_InitProfiles")()
    local ok, why = Public("MSUF_Profiles_ImportIntoNewProfile")("Yulu Style", "MSUF3:yulu")
    assert(ok, why)
    Public("MSUF_EnsureDB")()
    local db, config = env.MSUF_DB, core.UF.Config
    config.Refresh()
    local p, t = config.GetSpec("player"), config.GetSpec("target")
    for _, key in ipairs({"player","target","pet","targettarget"}) do
        local c, r = config.GetSpec(key), db[key]
        assert(c.text.powerLayer > r.texLayerLevel and c.text.healthLayer > r.texLayerLevel)
        assert(c.portrait.placement=="DETACHED")
        assert(r.texLayerEnabled and r.texLayerCustomTexturePath:find("MSUF_Suite\\Media\\Yulu",1,true))
        assert(c.portrait.enabled and r.portraitPlacement=="DETACHED")
        assert(c.width==r.width and c.height==r.height)
    end
    assert(p.width==186 and p.height==46 and t.width==186 and t.height==46)
    assert(p.portrait.render=="CLASS" and t.portrait.render=="CLASS")
    assert(p.power.colors.MANA.g > .6 and db.general.healthGradientHighG > .9)
    assert(p.text.directHealthRightY==-33 and t.text.directHealthLeftY==-33)
    assert(p.portrait.shape=="CIRCLE" and t.portrait.shape=="CIRCLE")
    assert(db.player.portraitCastSpellIcon and db.target.portraitCastSpellIcon)
    assert(p.power.enabled and t.power.enabled and not p.power.detached and not t.power.detached)
    assert(p.text.healthRight=="CURPERCENT" and t.text.healthLeft=="PERCENTCUR")
    assert(p.text.powerLeft=="CURMAX" and t.text.powerRight=="CURMAX")
    assert(db.gf_party.growth=="UP" and not db.gf_party.showPlayer and db.gf_raid.unitsPerColumn==5)
end
"""


def main():
    root = Path(sys.argv[1]).resolve()
    host = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root.parent / "MidnightSimpleUnitFrames-7.0"
    frames = literal(PRESETS / "YuluFactory.lua", "Suite.YuluFramesCompact")
    fixtures = {"MSUF3:yulu": decode(frames, "MSUF3:")}
    for name in ("YuluFrame", "YuluCompanion"):
        assert (yulu.MEDIA / (name + ".tga")).read_bytes() == yulu.plate(name == "YuluCompanion")
    defaults = host / "MidnightSimpleUnitFrames/State/Defaults"
    for name, key in (("FactoryData", "FACTORY"), ("ForeverFactory", "FOREVER_FACTORY")):
        compact = literal(defaults / f"MSUF_Defaults_{name}.lua", f"MSUF.MSUF_{key}_DEFAULT_PROFILE_COMPACT")
        fixtures[compact] = decode(compact, "MSUF3:")
    script = CHECK.replace("FIXTURES", lua_literal(fixtures), 1)
    return subprocess.run([LUA, "-", str(host)], input=script, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
