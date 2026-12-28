"""Installer swatches match the real factories and palette styles on both clients.

Only the bundled profile copies and owned preview frames may change. This uses
actual decoded Modern/Forever profiles, normalized by ProfileIO, and compares
all six palette chips with the actual staged install colors.
"""
import re
import subprocess
import sys
from pathlib import Path

from suite_factory_profile_smoke import HARNESS as SETUP, LUA, lua_literal
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_forever_factory_preview import decode
from build_modern_dark_factory import literal
from factory_sources import factory_file


CHECK = r"""
local profiles = {}
GetTimePreciseSec = function() return 1 end
MSUF_TryDecodeCompactString = function(text)
    decodes = decodes + 1
    -- Keep each Lua 5.1 branch short even with all factories expanded.
    if text == Suite.RetailProfileModuleCompact:sub(8) then return Copy(MODERN) end
    if text == Suite.ModernDarkModuleCompact:sub(8) then return Copy(DARK) end
    if text == Suite.BlizzardModuleCompact:sub(8) then return Copy(BLIZZARD) end
    if text == Suite.CenteredModuleCompact:sub(8) then return Copy(CENTERED_DATA) end
    if text == Suite.GlowModuleCompact:sub(8) then return Copy(GLOW_DATA) end
    if text == Suite.CinematicModuleCompact:sub(8) then return Copy(CINEMATIC_DATA) end
    if text == Suite.YuluModuleCompact:sub(8) then return Copy(YULU_DATA) end
    if text == Suite.DeckModuleCompact:sub(8) then return Copy(DECK_DATA) end
    if text == Suite.NexusModuleCompact:sub(8) then return Copy(NEXUS) end
    if text == Suite.WayfarerModuleCompact:sub(8) then return Copy(WAYFARER) end
    if text == Suite.PreMidnightModuleCompact:sub(8) then return Copy(PRE_MIDNIGHT) end
end
Suite.ModernDarkModuleCompact = "MSUFM1:MSUF3:dark"
Suite.BlizzardModuleCompact = "MSUFM1:MSUF3:blizzard"
Suite.CenteredModuleCompact = "MSUFM1:MSUF3:centered"
Suite.GlowModuleCompact = "MSUFM1:MSUF3:glow"
Suite.CinematicModuleCompact = "MSUFM1:MSUF3:cinematic"
Suite.YuluModuleCompact = "MSUFM1:MSUF3:yulu"
Suite.DeckModuleCompact = "MSUFM1:MSUF3:deck"
Suite.NexusModuleCompact = "MSUFM1:MSUF3:nexus"
Suite.WayfarerModuleCompact = "MSUFM1:MSUF3:wayfarer"
Suite.PreMidnightModuleCompact = "MSUFM1:MSUF3:pre-midnight"
profiles.modernDark = assert(Suite.ProfileIO.PrepareProfile(Suite.ModernDarkModuleCompact, false))
profiles.blizzard = assert(Suite.ProfileIO.PrepareProfile(Suite.BlizzardModuleCompact, false))
profiles.centered = assert(Suite.ProfileIO.PrepareProfile(Suite.CenteredModuleCompact, false))
profiles.glow = assert(Suite.ProfileIO.PrepareProfile(Suite.GlowModuleCompact, false))
profiles.cinematic = assert(Suite.ProfileIO.PrepareProfile(Suite.CinematicModuleCompact, false))
profiles.yulu = assert(Suite.ProfileIO.PrepareProfile(Suite.YuluModuleCompact, false))
profiles.deck = assert(Suite.ProfileIO.PrepareProfile(Suite.DeckModuleCompact, false))
profiles.nexus = assert(Suite.ProfileIO.PrepareProfile(Suite.NexusModuleCompact, false))
profiles.wayfarer = assert(Suite.ProfileIO.PrepareProfile(Suite.WayfarerModuleCompact, false))
profiles.preMidnight = assert(Suite.ProfileIO.PrepareProfile(Suite.PreMidnightModuleCompact, false))
local originals = Copy(profiles)
local function Equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function Nothing() end
local function Frame(parent)
    local frame = { parent = parent, shown = true, scripts = {} }
    function frame:SetSize(w, h) self.width, self.height = w, h end
    function frame:SetWidth(w) self.width = w end
    function frame:SetHeight(h) self.height = h end
    function frame:SetPoint(...) self.point = { ... } end
    function frame:SetTexture(value) self.texture = value end
    function frame:SetTexCoord(...) self.coords = { ... } end
    function frame:SetColorTexture(...) self.color = { ... } end
    function frame:SetText(value) self.text = value end
    function frame:GetParent() return self.parent end
    function frame:GetEffectiveScale() return 1 end
    function frame:SetScript(key, callback) self.scripts[key] = callback end
    function frame:GetScript(key) return self.scripts[key] end
    function frame:HookScript(key, callback)
        local before = self.scripts[key]
        self.scripts[key] = function(...)
            if before then before(...) end
            callback(...)
        end
    end
    function frame:SetShown(value) self.shown = value end
    function frame:Show() self:SetShown(true) end
    function frame:Hide() self:SetShown(false) end
    function frame:IsVisible() return self.shown and (not parent or parent:IsVisible()) end
    function frame:CreateTexture() return Frame(self) end
    function frame:CreateFontString() return Frame(self) end
    return setmetatable(frame, { __index = function(_, key) return key:find("^%u") and Nothing or nil end })
end
CreateFrame = function(_, _, parent) return Frame(parent) end
local window, reads, choices = Frame(), 0, {}
local page = Frame(window)
window.layoutPreview = { known = {} }
for _, name in ipairs({ "InstallerProfiles", "InstallerAppearance", "InstallerGallery" }) do
    assert(loadfile(root .. "/MSUF_Suite/Core/" .. name .. ".lua"))("MSUF_Suite", Suite)
end
local Gallery, A = Suite.InstallerGallery, Suite.InstallerAppearance
local Style = A.Style
A.Style = function(panel, selected, ...)
    panel.selected = selected
    return Style(panel, selected, ...)
end
Gallery.Build(window, page, { chooseLayout = function(layout) choices.layout = layout end,
    chooseLook = function(look) choices.look = look end,
    previewProfile = function(layout) reads = reads + 1; return profiles[layout] end })
local function Paint(layout, look)
    Gallery.Paint(window, { layout = layout, look = look ~= "authored" and look or nil, frames = true })
end
local function Expected(layout, look)
    if layout ~= "modernDark" then look = "authored" end
    local copy = Copy(profiles[layout])
    if look ~= "authored" then assert(Suite.Suite.StyleProfile(copy, look)) end
    return copy.suite.modules.damageMeter
end
local function Color(actual, hex, message)
    local r, g, b = Suite.RGB(hex)
    assert(actual and math.abs(actual[1] - r) < 0.000001 and math.abs(actual[2] - g) < 0.000001
        and math.abs(actual[3] - b) < 0.000001, message .. ": incorrect RGB")
end
-- Every card shows its own cell of the client's sheet, inside the card.
local function CheckCards()
    local sheet = client == "forever" and "SetupPresetsForever.blp" or "SetupPresetsRetail.blp"
    local cells = {}
    for index, card in ipairs(window.layoutCards) do
        local picture = card.picture
        local left, right, top, bottom = unpack(picture.coords)
        assert(card.layout == Suite.InstallerProfiles.Layouts[index][1] and picture.texture:match("[^\\]+$") == sheet,
            card.layout .. ": picture of another client")
        assert(left >= 0 and left < right and right <= 1 and top >= 0 and top < bottom and bottom <= 1,
            card.layout .. ": picture leaves its sheet")
        for _, cell in ipairs(cells) do
            assert(right <= cell[1] or cell[2] <= left or bottom <= cell[3] or cell[4] <= top, card.layout .. ": picture of another preset")
        end
        cells[index] = picture.coords
        assert(picture.point[4] + picture.width <= card.width and -picture.point[5] + picture.height <= card.height,
            card.layout .. ": picture leaves its card")
        card.scripts.OnClick(card)
        assert(choices.layout == card.layout, "card selects a different preset")
    end
    assert(#cells == 10)
end
local looks = { "authored", "midnight", "midnightDark", "foreverGlass", "cleanModern", "classColor" }
local slots = { "bgColor", "borderColor", "barColor", "leftColor" }
local paints = 0
local layouts = { "preMidnight", "blizzard", "modernDark", "wayfarer", "nexus", "centered", "deck", "glow", "cinematic", "yulu" }
CheckCards()
Paint("modernDark", "authored")
assert(reads == 0 and window.colors[1]:IsVisible() and not window.colors[1].swatches[1]:IsVisible(),
    "painting the page reads a preset the scene has not read yet")
for _, layout in ipairs(layouts) do window.layoutPreview.known[layout] = true end
for _, layout in ipairs(layouts) do
    for _, look in ipairs(looks) do
        Paint(layout, look)
        for _, card in ipairs(window.layoutCards) do
            assert(card:IsVisible() and card.selected == (card.layout == layout), "layout highlight lost")
        end
        local palettes = layout == "modernDark"
        for index, control in ipairs(window.colors) do
            local expected = Expected(layout, looks[index])
            assert(control.selected == (looks[index] == look), "palette highlight lost")
            for slot, swatch in ipairs(control.swatches) do
                assert(swatch:IsVisible() == palettes, "palette visibility differs from applied reference style")
                if palettes then
                    Color(swatch.color, expected[slots[slot]], looks[index] .. " swatch " .. slot)
                end
                assert(swatch.point[4] + swatch.width <= control.width
                    and -swatch.point[5] + swatch.height <= control.height, "swatch leaves button")
            end
            control.scripts.OnClick(control)
            assert(choices.look == (looks[index] ~= "authored" and looks[index] or nil),
                "preview button selects a different palette")
            control.scripts.OnEnter(control)
            assert(window.paletteName.text == Suite.InstallerProfiles.Palettes[index][2], "palette under the mouse is not named")
            control.scripts.OnLeave(control)
            assert(window.paletteName.text == Suite.InstallerProfiles.LookLabel(look), "chosen palette is not named")
        end
        paints = paints + 1
    end
end
assert(reads == #looks, "presets without a palette choice request extra factory profiles")
assert(decodes == #layouts, "painting redecoded full profiles")
assert(Equal(originals, profiles), "preview modified the authored profiles")
assert(Suite.DB == nil and MSUF_DB == nil and MSUFSuiteDB == nil, "preview initialized saved settings")
assert(#reported == 0, tostring(reported[1]))
local class = Expected("modernDark", "classColor").barColor
assert(class ~= "e6ecf2", "Class Style is not a character color")
print("Installer preview on " .. client .. ": " .. paints .. " layout/palette states, class " .. class
    .. ", ten preset pictures, six swatch strips; no authored or saved-setting writes")
"""


def main():
    root = Path(sys.argv[1])
    core = root / "MSUF_Suite/Core"
    modern_source = (core / "RetailProfile.lua").read_text(encoding="utf-8")
    modern_compact = "".join(re.findall(r"\[\[(.*?)\]\]",
        modern_source.split("Suite.RetailProfileSkinCompact =")[0], re.S))
    modern = decode(modern_compact, "MSUFM1:MSUF3:")
    dark = decode(literal(factory_file(root, "ModernDarkFactory.lua"), "Suite.ModernDarkModuleCompact"), "MSUFM1:MSUF3:")
    blizzard = decode(literal(factory_file(root, "BlizzardFactory.lua"), "Suite.BlizzardModuleCompact"), "MSUFM1:MSUF3:")
    setup = SETUP.split("local S, defaults")[0].replace("ENVELOPE", lua_literal(modern), 1)
    centered = decode(literal(factory_file(root, "CenteredFactory.lua"), "Suite.CenteredModuleCompact"), "MSUFM1:MSUF3:")
    glow = decode(literal(factory_file(root, "GlowFactory.lua"), "Suite.GlowModuleCompact"), "MSUFM1:MSUF3:")
    cinematic = decode(literal(factory_file(root, "CinematicFactory.lua"), "Suite.CinematicModuleCompact"), "MSUFM1:MSUF3:")
    yulu = decode(literal(factory_file(root, "YuluFactory.lua"), "Suite.YuluModuleCompact"), "MSUFM1:MSUF3:")
    deck = decode(literal(factory_file(root, "DeckFactory.lua"), "Suite.DeckModuleCompact"), "MSUFM1:MSUF3:")
    nexus = decode(literal(factory_file(root, "NexusFactory.lua"), "Suite.NexusModuleCompact"), "MSUFM1:MSUF3:")
    wayfarer = decode(literal(factory_file(root, "WayfarerFactory.lua"), "Suite.WayfarerModuleCompact"), "MSUFM1:MSUF3:")
    video = decode(literal(factory_file(root, "PreMidnightDefaults.lua"), "Suite.PreMidnightModuleCompact"), "MSUFM1:MSUF3:")
    for client in ("retail", "forever"):
        for character in ("WARLOCK", "PALADIN"):
            color = "r = 0.58, g = 0.51, b = 0.79" if character == "WARLOCK" else "r = 0.96, g = 0.55, b = 0.73"
            fixture = 'UnitClass = function() return "Test", "' + character + '" end\n'
            fixture += "C_ClassColor = { GetClassColor = function() return { "
            fixture += color + " } end }\n"
            script = fixture + setup + CHECK.replace("MODERN", lua_literal(modern), 1)
            script = script.replace("DARK", lua_literal(dark), 1)
            script = script.replace("BLIZZARD", lua_literal(blizzard), 1)
            script = script.replace("CENTERED_DATA", lua_literal(centered), 1)
            script = script.replace("GLOW_DATA", lua_literal(glow), 1)
            script = script.replace("CINEMATIC_DATA", lua_literal(cinematic), 1)
            script = script.replace("YULU_DATA", lua_literal(yulu), 1)
            script = script.replace("DECK_DATA", lua_literal(deck), 1)
            script = script.replace("NEXUS", lua_literal(nexus), 1)
            script = script.replace("WAYFARER", lua_literal(wayfarer), 1)
            script = script.replace("PRE_MIDNIGHT", lua_literal(video), 1)
            run = subprocess.run([LUA, "-", str(root), client, "RetailProfile.lua"], input=script,
                text=True, capture_output=True, errors="replace", cwd=root)
            if run.returncode:
                raise SystemExit(run.stdout + run.stderr)
            print(run.stdout.strip())


if __name__ == "__main__":
    main()
