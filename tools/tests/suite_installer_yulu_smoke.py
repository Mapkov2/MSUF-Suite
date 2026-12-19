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
local host, root = arg[1], arg[2]
local suite, panel = {}, {}
assert(loadfile(root .. "/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite", suite)
function panel:SetTexCoord(...) self.uv={...} end
function panel:SetTexture(t) self.tex=t end
function panel:SetVertexColor(r,g,b,a) self.tint={r,g,b,a} end
function panel:ClearTextureSlice() self.slice=nil end
function panel:SetColorTexture(r,g,b,a) self.solid={r,g,b,a} end
local skin = suite.Skin
assert(not skin.PaintPanelFill(panel,true,nil,0,0,0,.56) and panel.solid[4]==.56)
MapkoSkin = {addonName="MSUF_Suite_Skin",DB={geometry={radius=6}},Geometry={
    Resolve=function() return {fill="rounded",slice=true} end,
    ConfigureShape=function(texture,asset,geometry) texture.slice=asset end,
    SuiteRevision=function() return 0 end,
    LookControlShape=function() return "round" end,
}}
skin.enabled=true
local rounded = skin.PaintPanelFill(panel,true,false,0,0,0,.61)
assert(rounded and panel.slice=="rounded" and panel.tint[4]==.61)
local shape=skin.PaintBarFill(panel,2,nil,0,0,0,.60)
assert(shape==2 and panel.slice=="rounded")
shape=skin.PaintBarFill(panel,4,shape,0,0,0,.60)
assert(shape==4 and not panel.slice and panel.uv[1]==1 and panel.tex:match("BarEnd.tga$"))
shape=skin.PaintBarFill(panel,3,shape,0,0,0,.60)
assert(shape==3 and panel.uv[1]==0 and panel.uv[2]==1)
shape=skin.PaintBarFill(panel,5,shape,1,1,1,1)
assert(shape==5 and panel.tex:match("BarMedallion.tga$"))
assert(not skin.PaintBarFill(panel,1,shape,.1,.2,.3,.8) and panel.solid[4]==.8)
skin.enabled=false
assert(not skin.PaintPanelFill(panel,true,rounded,.1,.2,.3,.8))
assert(not panel.slice and panel.tint[1]==1 and panel.solid[4]==.8)
MapkoSkin=nil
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
    -- A new profile can select all artwork from the host's actual dropdown
    -- before importing any preset or loading the factory data addon.
    local addon = {}
    for _, file in ipairs({"Platform", "InstallerYulu"}) do
        local chunk = assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))
        setfenv(chunk, env)
        chunk("MSUF_Suite", addon)
    end
    local items = {}
    for _, item in ipairs(core.UI.StatusBarTextureItems("Use bar texture")) do
        items[item.value] = item.texturePreview
    end
    local resolve = core.TextureLayer.ResolveLayerTexture
    local fill = "Interface\\AddOns\\MSUF_Suite\\Media\\BlizzardFrames\\HealthFill.tga"
    assert(items["MSUF Blizzard Health"] == fill, "missing Suite Blizzard health texture in the host dropdown")
    assert(core.Media.ResolveTextureCandidate("MSUF Blizzard Health") == fill)
    for _, kind in ipairs({"Frame", "Companion", "Party"}) do
        local key = "MSUF Yulu " .. kind
        local path = "Interface\\AddOns\\MSUF_Suite\\Media\\Yulu" .. kind .. ".tga"
        assert(items[key] == path, key)
        assert(resolve({texLayerSourceMode="SHAREDMEDIA", texLayerTexture=key}, "texLayer") == path, key)
        assert(resolve({texLayerSourceMode="CUSTOM", texLayerCustomTexturePath=path}, "texLayer") == path)
    end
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
        local art = (key=="player" or key=="target") and "MSUF Yulu Frame" or "MSUF Yulu Companion"
        assert(r.texLayerEnabled and r.texLayerSourceMode=="SHAREDMEDIA" and r.texLayerTexture==art)
        assert(resolve(r, "texLayer")==items[art] and r.texLayerMirrorH==(key=="target"))
        assert(c.portrait.enabled and r.portraitPlacement=="DETACHED")
        assert(c.width==r.width and c.height==r.height)
    end
    assert(p.width==186 and p.height==46 and t.width==186 and t.height==46)
    assert(p.portrait.render=="CLASS" and t.portrait.render=="CLASS")
    local rested = p.status.resting
    assert(rested.enabled and rested.symbol=="rested_blizzard_animated" and rested.anchor=="TOPLEFT")
    assert(rested.x==-30 and rested.y==45 and rested.size==29)
    assert(not p.alpha.fadeIn and t.alpha.fadeIn and config.GetSpec("pet").alpha.fadeIn)
    assert(config.GetSpec("targettarget").alpha.fadeIn and config.GetSpec("focus").alpha.fadeIn)
    assert(db.auras3.shared.animateNewIcons)
    assert(p.power.colors.MANA.g > .73 and p.power.colors.RAGE.g > .42)
    assert(p.health.gradientHighG > .9 and p.health.gradientLowG > .42)
    assert(p.text.healthRightFontSize==11 and t.text.healthLeftFontSize==11)
    assert(p.text.powerLeftFontSize==11 and t.text.powerRightFontSize==11)
    assert(p.text.directHealthRightY==-33 and t.text.directHealthLeftY==-33)
    for _, spec in ipairs({p,t}) do
        assert(spec.portrait.border.style=="CUSTOM" and spec.portrait.border.r<.05)
        assert(spec.health.lossStyle=="ember" and spec.health.gainStyle=="sweep")
        assert(spec.text.healthColorByHealth and spec.text.powerColorByType)
        assert(spec.health.chunked and spec.health.fxColors.emberG>.7 and spec.power.smooth)
    end
    assert(db.general.castbarShowSpark and db.general.castbarShowGlow and not db.general.castbarSparkOverflow)
    assert(p.portrait.flip and not t.portrait.flip)
    assert(p.portrait.shape=="CIRCLE" and t.portrait.shape=="CIRCLE")
    assert(db.player.portraitCastSpellIcon and db.target.portraitCastSpellIcon)
    assert(p.power.enabled and t.power.enabled and not p.power.detached and not t.power.detached)
    assert(p.text.healthRight=="CURPERCENT" and t.text.healthLeft=="PERCENTCUR")
    assert(p.text.powerLeft=="CURMAX" and t.text.powerRight=="CURMAX")
    local gf=core.GF
    gf.InvalidateConfCache()
    gf.InvalidateCompiledSpecs()
    local group=gf.CompileSpec("party")
    assert(db.gf_party.barTexture=="MSUF Yulu Party" and db.gf_party.barBackgroundTexture==db.gf_party.barTexture)
    assert(group.health.texture==items[db.gf_party.barTexture],group.health.texture)
    assert(group.power.enabled and group.power.detached and group.power.detachedY==22)
    assert(group.power.texture~=group.health.texture and group.power.detachedHeight==5)
    assert(group.text.nameAnchor=="CENTER" and group.text.nameY < -16 and group.text.healthRightY>8)
    local raid=gf.CompileSpec("raid")
    assert(raid.text.nameAnchor=="CENTER" and raid.text.nameY<0 and raid.text.healthCenterY>0)
    assert(db.gf_party.growth=="UP" and not db.gf_party.showPlayer and db.gf_raid.unitsPerColumn==5)
end
"""


def check_value_strip(profile):
    # Contrast against the lightest part of the unit frame's value strip. Include
    # low health, not just the easy full-health case.
    def luminance(rgb):
        def linear(c):
            return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4
        return sum(weight * linear(c) for weight, c in zip((.2126, .7152, .0722), rgb))

    backdrop = max(yulu.plate_pixel(x, 59, False)[0] for x in range(72, 255)) / 255
    general = profile[b"general"]
    colors = list(general[b"powerColorOverrides"].values())
    for stop in (b"Low", b"Mid", b"High"):
        colors.append([general[b"healthGradient" + stop + channel] for channel in (b"R", b"G", b"B")])
    for rgb in colors:
        assert (luminance(rgb) + .05) / (luminance([backdrop] * 3) + .05) >= 4.5, rgb


def main():
    root = Path(sys.argv[1]).resolve()
    host = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root.parent / "MidnightSimpleUnitFrames-7.0"
    frames = literal(PRESETS / "YuluFactory.lua", "Suite.YuluFramesCompact")
    fixtures = {"MSUF3:yulu": decode(frames, "MSUF3:")}
    check_value_strip(fixtures["MSUF3:yulu"][b"payload"])
    for name, image in yulu.artwork_files():
        assert (yulu.MEDIA / (name + ".tga")).read_bytes() == image
        if name in ("YuluFrame", "YuluCompanion"):
            # The outer corner is transparent and the rim edge has partial coverage.
            width = int.from_bytes(image[12:14], "little")
            bottom_edge = image[21:21 + 4 * width * 3:4]
            assert bottom_edge[0] == 0 and any(0 < alpha < 255 for alpha in bottom_edge)
        if name.startswith("Press"):
            assert image[18+(64*128+64)*4+3]==0 and max(image[21::4])>=245
    defaults = host / "MidnightSimpleUnitFrames/State/Defaults"
    for name, key in (("FactoryData", "FACTORY"), ("ForeverFactory", "FOREVER_FACTORY")):
        compact = literal(defaults / f"MSUF_Defaults_{name}.lua", f"MSUF.MSUF_{key}_DEFAULT_PROFILE_COMPACT")
        fixtures[compact] = decode(compact, "MSUF3:")
    script = CHECK.replace("FIXTURES", lua_literal(fixtures), 1)
    return subprocess.run([LUA, "-", str(host), str(root)], input=script, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
