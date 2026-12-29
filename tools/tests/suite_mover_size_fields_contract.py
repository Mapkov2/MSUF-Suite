"""Every Suite Edit Mode element shows its size only as popup fields.

The host popup prints a read-only "W ... H ..." line unless an element is
registered with sizeSummary = false. MSUF_Suite_Modules/EditMode.lua (Element)
sets it for every owned mover and the Skin's micro bar sets it on its own
element, so a size the popup shows is always a field the user can edit.

SIZE_FIELDS pins every S.RegisterOwnedMover call site to the popup fields that
edit its size (width, height or what plays that role, scale; existing size
fields of other kinds stay listed). A new call site fails until it is pinned
here with its size fields, or with none when its size is not a setting.

An inline spec is read from its own table: the strings of its sizeKeys list
and its controls' `id = "..."`. A spec built elsewhere (BUILT) is read from
its builder's text between two markers, without historyKeys/resetKeys lists.

Usage: python tools/tests/suite_mover_size_fields_contract.py <tree root>
"""

import re
import sys
from pathlib import Path

QOL = "MSUF_Suite_QualityOfLife/"
SIZE_FIELDS = {
    'MSUF_Suite_ActionBars/Controller.lua:"bar" .. index': ("size",),
    'MSUF_Suite_Bags/BagWindow.lua:"combined"': ("size",),
    'MSUF_Suite_Bags/BagWindow.lua:"reagent"': (),
    'MSUF_Suite_Bags/BagWindow.lua:"bank"': ("size",),
    'MSUF_Suite_BuffReminders/Controller.lua:"buffs"': ("size",),
    'MSUF_Suite_CharacterPanel/ReputationBar.lua:ID': (),
    'MSUF_Suite_Chat/Controller.lua:"window"': ("windowWidth", "windowHeight"),
    'MSUF_Suite_Chat/Controller.lua:id': (),
    'MSUF_Suite_Chat/Messenger.lua:"launcher"': (),
    'MSUF_Suite_CooldownManager/Exports.lua:SLOTS[i].key': ("size", "height", "barWidth", "barHeight"),
    'MSUF_Suite_CooldownManager/Exports.lua:"assistIcon"': ("size",),
    'MSUF_Suite_CooldownManager/Exports.lua:"readyPulse"': ("size",),
    'MSUF_Suite_DamageMeter/Controller.lua:list[i].elementID': ("width", "height", "scale"),
    'MSUF_Suite_DamageMeter/Controller.lua:"timer"': ("size",),
    'MSUF_Suite_DataTexts/Movers.lua:"bar" .. i': ("width", "height"),
    'MSUF_Suite_HUD/Announcements.lua:"banner"': ("scale",),
    'MSUF_Suite_HUD/ChamberControls.lua:"controls"': (),
    'MSUF_Suite_HUD/Objectives.lua:"questItem"': ("questItemSize",),
    'MSUF_Suite_HUD/Objectives.lua:"tracker"': ("width", "height", "scale"),
    'MSUF_Suite_HUD/QuestProgress.lua:"notices"': ("width", "scale"),
    'MSUF_Suite_Minimap/Controller.lua:"map"': ("size",),
    QOL + 'ActionTracker.lua:"actions"': ("width", "rowHeight", "scale"),
    QOL + 'BattleNetToast.lua:"toast"': ("scale",),
    QOL + 'BattleRes.lua:"charges"': ("width", "height", "scale"),
    QOL + 'BurningRushCue.lua:"combat"': ("scale",),
    QOL + 'CombatText/SelfCombatText.lua:"text"': ("width", "fontSize", "distance"),
    QOL + 'Combat/CombatMovementCue.lua:"combat"': ("scale",),
    QOL + 'Combat/CombatPetStatus.lua:"warning"': ("scale",),
    QOL + 'Combat/CombatStatsHUD.lua:"fps"': ("scale",),
    QOL + 'Combat/CombatStatsHUD.lua:"combat"': ("width", "scale"),
    QOL + 'CursorEffects.lua:"gcd"': ("gcdSize",),
    QOL + 'DurabilityAlert.lua:"warning"': ("width", "height", "scale"),
    QOL + 'EnemyCastStack.lua:"casts"': ("width", "rowHeight", "scale"),
    QOL + 'Experience/ExperienceBar.lua:"experience"': ("width", "height", "scale"),
    QOL + 'Group/GroupBloodlust.lua:"lockout"': ("width", "height", "scale"),
    QOL + 'Group/GroupDeathAlert.lua:"notice"': ("scale",),
    QOL + 'Group/GroupRaidShortcuts.lua:"tools"': ("panelScale",),
    QOL + 'HUDVisibility.lua:"alerts"': ("alertSize",),
    QOL + 'InnervateCue.lua:"alert"': ("width", "height", "scale"),
    QOL + 'LoadoutReminder.lua:"reminder"': ("scale",),
    QOL + 'Loot/LootRolls.lua:"lootrolls"': ("width", "rowHeight", "scale"),
    QOL + 'Loot/LootToastFilter.lua:"notices"': ("scale",),
    QOL + 'Loot/LootWindow.lua:"lootwindow"': ("width", "rowHeight", "scale"),
    QOL + 'Loot/LootWindow.lua:"lootfeed"': ("width", "rowHeight", "scale"),
    QOL + 'Navigation/FlightTimer.lua:"flight"': ("width", "scale"),
    QOL + 'Navigation/NavigationHUD.lua:"map"': ("mapWidth",),
    QOL + 'Navigation/NavigationHUD.lua:"compass"': ("compassWidth",),
    QOL + 'PlayerAuras.lua:"buffs"': ("iconWidth", "iconHeight"),
    QOL + 'PlayerAuras.lua:"debuffs"': ("debuffIconWidth", "debuffIconHeight"),
    QOL + 'PopupAttention.lua:"popup"': ("minHeight",),
    QOL + 'ProcAlerts.lua:"alerts"': ("scale",),
    QOL + 'Skyriding.lua:"flight"': ("width", "barHeight", "scale"),
    QOL + 'TargetDistance.lua:"distance"': ("width", "scale"),
    QOL + 'TargetDistance.lua:"attached"': ("width", "scale"),
    'MSUF_Suite_Tooltips/TooltipDetails.lua:"tooltip"': (),
}
# Specs (or their size controls) built outside the call: builder file, start marker, end marker (None: file end).
BUILT = {
    'MSUF_Suite_ActionBars/Controller.lua:"bar" .. index':
        ("MSUF_Suite_ActionBars/Controller.lua", "local function Mover(index)", "function M:RegisterMovers()"),
    'MSUF_Suite_Bags/BagWindow.lua:"bank"': ("MSUF_Suite_Bags/BankWindow.lua", "BankWindow.mover = {", None),
    'MSUF_Suite_BuffReminders/Controller.lua:"buffs"':
        ("MSUF_Suite_BuffReminders/Anchors.lua", "function R.AnchorControls()", None),
    'MSUF_Suite_Chat/Controller.lua:"window"':
        ("MSUF_Suite_Chat/Controller.lua", "local function WindowSizeControl(", "local registered = S.RegisterOwnedMover("),
    'MSUF_Suite_CooldownManager/Exports.lua:SLOTS[i].key':
        ("MSUF_Suite_CooldownManager/Exports.lua", "local ICON_CONTROLS", "local function AssistMover()"),
    'MSUF_Suite_CooldownManager/Exports.lua:"assistIcon"':
        ("MSUF_Suite_CooldownManager/Exports.lua", "local function AssistMover()", "local function TimerMover("),
    'MSUF_Suite_CooldownManager/Exports.lua:"readyPulse"':
        ("MSUF_Suite_CooldownManager/Exports.lua", "movers.pulse = ", 'S.RegisterOwnedMover(ID, "readyPulse"'),
    'MSUF_Suite_DamageMeter/Controller.lua:list[i].elementID':
        ("MSUF_Suite_DamageMeter/Controller.lua", "movers[i] = {", "movers.timer = {"),
    'MSUF_Suite_DamageMeter/Controller.lua:"timer"':
        ("MSUF_Suite_DamageMeter/Controller.lua", "movers.timer = {", "function M:RegisterMovers()"),
    'MSUF_Suite_DataTexts/Movers.lua:"bar" .. i':
        ("MSUF_Suite_DataTexts/Movers.lua", "local function Spec(module, index)", "local function Changed(module)"),
    QOL + 'PlayerAuras.lua:"buffs"': (QOL + "PlayerAuras.lua", "local BUFF_LAYOUT", "local DEBUFF_LAYOUT"),
    QOL + 'PlayerAuras.lua:"debuffs"': (QOL + "PlayerAuras.lua", "local DEBUFF_LAYOUT", "local DEBUFF_LABELS"),
}
# Elements registered with the host API directly, outside S.RegisterOwnedMover.
DIRECT = {"MSUF_Suite_Skin/Adapters/OwnedMicroBarEditMode.lua": ("size",)}
READOUT_OFF = re.compile(r"\bsizeSummary\s*=\s*false\s*,")
CALL = re.compile(r"\bS\.RegisterOwnedMover\(")
LISTS = re.compile(r"\b(?:historyKeys|resetKeys)\s*=\s*\{[^{}]*\}")
SIZE_KEYS = re.compile(r"\bsizeKeys\s*=\s*\{([^{}]*)\}")
CONTROL_ID = re.compile(r"\bid\s*=\s*\"([^\"]+)\"")
QUOTED = re.compile(r"\"([^\"]+)\"")


def arguments(text, start):
    """Top-level argument texts of the call whose "(" is at start; strings and comments skipped."""
    args, depth, index, begin = [], 0, start, start + 1
    while index < len(text):
        char = text[index]
        if char in "\"'":
            index += 1
            while text[index] != char:
                index += 2 if text[index] == "\\" else 1
        elif text.startswith("--", index):
            index = text.find("\n", index)
        elif char in "({":
            depth += 1
        elif char in ")}":
            depth -= 1
            if depth == 0:
                args.append(text[begin:index])
                return [" ".join(arg.split()) for arg in args]
        elif char == "," and depth == 1:
            args.append(text[begin:index])
            begin = index + 1
        index += 1
    raise ValueError("unbalanced call at %d" % start)


def inline_fields(spec):
    found = set(CONTROL_ID.findall(spec))
    for keys in SIZE_KEYS.findall(spec):
        found.update(QUOTED.findall(keys))
    return found


def built_fields(text, start, stop):
    begin = text.index(start)
    end = text.index(stop, begin) if stop else len(text)
    return set(QUOTED.findall(LISTS.sub("", text[begin:end])))


def self_test():
    text = 'S.RegisterOwnedMover(ID, "a", { label = "x (y)", -- "z", )\n sizeKeys = { "width", "scale" } })'
    args = arguments(text, text.index("("))
    assert args[:2] == ["ID", '"a"'] and inline_fields(args[2]) == {"width", "scale"}
    assert inline_fields('{ historyKeys = { "width" }, extraControls = { { id = "size" } } }') == {"size"}
    assert built_fields('a { historyKeys = { "width" }, x("size") } b', "a", "b") == {"size"}


def main():
    root = Path(sys.argv[1]).resolve()
    self_test()
    problems, seen = [], set()
    for path in sorted(root.glob("MSUF_Suite*/**/*.lua")):
        rel = path.relative_to(root).as_posix()
        text = path.read_bytes().decode("utf-8").replace("\r\n", "\n")
        for line in text.split("\n"):
            if "sizeSummary" in line.split("--", 1)[0] and not READOUT_OFF.search(line):
                problems.append("%s: sizeSummary is only ever false (%s)" % (rel, line.strip()))
        for match in CALL.finditer(text):
            if text[max(0, match.start() - 9):match.start()] == "function ":
                continue
            args = arguments(text, match.end() - 1)
            key = rel + ":" + args[1]
            seen.add(key)
            if key not in SIZE_FIELDS:
                problems.append("new mover %s: pin its size fields in SIZE_FIELDS" % key)
                continue
            builder = BUILT.get(key)
            if builder:
                found = built_fields((root / builder[0]).read_text(encoding="utf-8"), builder[1], builder[2])
            else:
                found = inline_fields(args[2])
            for field in SIZE_FIELDS[key]:
                if field not in found:
                    problems.append("%s lost its size field %s" % (key, field))
    for key in sorted(set(SIZE_FIELDS) - seen):
        problems.append("pinned mover %s is gone" % key)
    readout = {"MSUF_Suite_Modules/EditMode.lua": None}
    readout.update(DIRECT)
    for rel, fields in readout.items():
        text = (root / rel).read_text(encoding="utf-8")
        if len(READOUT_OFF.findall(text)) != 1:
            problems.append("%s does not register its element with sizeSummary = false" % rel)
        for field in fields or ():
            if field not in set(CONTROL_ID.findall(text)):
                problems.append("%s lost its size field %s" % (rel, field))
    for problem in problems:
        print("FAIL " + problem)
    if problems:
        return 1
    print("suite mover size fields: %d movers pinned, %d with size fields, readout off for all"
          % (len(seen), sum(1 for key in seen if SIZE_FIELDS[key])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
