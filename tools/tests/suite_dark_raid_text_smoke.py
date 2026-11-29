"""Compile the shipped Dark Raid data and paint its power/threat text."""

from pathlib import Path
import subprocess
import sys

from suite_factory_profile_smoke import LUA, lua_literal
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_dark_raid_factory import decode, literal


CHECK = r'''
local world = assert(loadfile(arg[1] .. "/tools/tests/client_world.lua"))().New(arg[1], arg[2])
world.env.AbbreviateNumbers = tostring
world.env.BreakUpLargeNumbers = tostring
world.widgets.Methods.SetFormattedText = function(self, format, ...)
    self:SetText(string.format(format, ...))
end
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local env, UF = world.env, world.core.UF
env.MSUF_DB = PROFILE
UF.Config.Refresh()

local function Paint(unit)
    local spec = assert(UF.Config.GetSpec(unit))
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    frame:SetSize(spec.width, spec.height)
    frame.MSUFUnitKey, frame.unit, frame.MSUFSpec = unit, unit, spec
    if spec.power.enabled then UF.elements.Power.Apply(frame, spec) end
    UF.elements.Text.Apply(frame, spec)
    return frame, spec
end

local player, spec = Paint("player")
assert(spec.showPowerText and spec.text.powerCenter == "CURRENT")
assert(spec.text.powerCenterFontSize < spec.power.detachedHeight, "player power text overflows its bar")
local point, owner, relative, x, y = player.powerTextCenter:GetPoint()
assert(point == "CENTER" and owner == player.targetPowerBar and relative == "CENTER" and x == 0 and y == 0)
UF.elements.PowerText.Update(player, "UNIT_POWER_UPDATE", "player", 78, 100, 0, "MANA")
assert(player.powerTextCenter:IsShown() and tostring(player.powerTextCenter:GetText()) == "78",
    "player resource value was " .. tostring(player.powerTextCenter:GetText()))

local target, spec = Paint("target")
assert(spec.showPowerText and spec.text.powerRight == "PERCENT")
local point, _, relative, x, y = target.powerTextRight:GetPoint()
assert(point == "BOTTOMRIGHT" and relative == "BOTTOMRIGHT" and x < 0 and y > 0)
UF.elements.PowerText.Update(target, "UNIT_POWER_UPDATE", "target", 61, 100, 0, "MANA")
assert(target.powerTextRight:IsShown() and target.powerTextRight:GetText() == "61%", "target resource percent was not painted")

local threat = UF.elements.ThreatIndicator
if arg[2] == "Forever" then
    for _, unit in ipairs({ "target", "focus", "boss1" }) do
        local frame, cfg = Paint(unit)
        cfg.status.testMode = true
        threat.Apply(frame, cfg)
        threat.Update(frame, "MSUF_TEST", unit)
        local plate = assert(frame.threatIndicatorPlate)
        local sample = assert(plate._msufThreatSample)
        assert(plate:IsShown() and sample:GetText() == "100%" and frame.threatIndicatorText:GetText() == "85%")
        local point, owner, relative, x, y = sample:GetPoint()
        local _, _, _, _, nameY = frame.nameText:GetPoint()
        local _, threatSize = sample:GetFont()
        local _, nameSize = frame.nameText:GetFont()
        assert(point == "BOTTOMLEFT" and owner == frame and relative == point and x >= 2 and y >= 1)
        assert(y + threatSize + 1 < cfg.height / 2 + nameY - nameSize / 2,
            unit .. " threat label and background overlap the main text row")
    end
else
    assert(threat == nil, "Retail should retain its client-specific threat capability")
end
print(arg[2] .. " Dark Raid power text and threat layout passed")
'''


def main():
    root = Path(sys.argv[1]).resolve()
    host = root.parent / "MidnightSimpleUnitFrames-7.0"
    source = root / "MSUF_Suite_Presets/DarkRaidFactory.lua"
    profile = decode(literal(source, "Suite.DarkRaidFramesCompact"), "MSUF3:")[b"payload"]
    script = CHECK.replace("PROFILE", lua_literal(profile), 1)
    for client in ("Mainline", "Forever"):
        result = subprocess.run([LUA, "-", str(host), client], input=script, text=True)
        if result.returncode:
            return result.returncode
    return 0


if __name__ == "__main__":
    sys.exit(main())
