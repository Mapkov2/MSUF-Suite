"""Accordion pages show no paragraphs (owner order 2026-12-01: long help texts and tooltips go away).

Cooldown manager, Buff reminders, Quality of Life, Dev Mode and the helpers they host are accordion pages. The
scan reads their sources and catalogs:

* A section shows no text under its header: the shared accordion builders (Menu/Controls.lua P.RuleSection and
  the module card body) draw no description or help paragraph.
* An inline hint (a literal given to P.Text or P.Description) is one sentence of at most 80 characters.
* A tooltip is one sentence of at most 100 characters: catalog rule tooltips and help, module descriptions (the
  installer's module tooltip), the Quality of Life feature tooltips, the per-spell popover's row help, choice and
  menu tooltips, and texts given to AddTooltip and ShowTip.
* A Quality of Life feature shows one tooltip: its help is keyed by the feature's first section only.

Usage: python tools/tests/suite_accordion_help_contract.py [repo root]
"""

import importlib.util
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("suite_locale_tool", ROOT / "tools" / "suite_locale_tool.py")
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

INLINE_MAX, TOOLTIP_MAX = 80, 100
OPTIONS, CATALOG = "MSUF_Suite_Options/Pages/", "MSUF_Suite/Core/Catalog/"
PAGE_FILES = sorted(
    [p.relative_to(ROOT).as_posix() for folder in ("CooldownManager", "BuffReminders", "QualityOfLife")
     for p in (ROOT / OPTIONS / folder).glob("*.lua")]
    + [OPTIONS + name + ".lua" for name in ("DevMode", "GraphicsPerformance", "ToolIntegration", "PlayerAuras",
                                             "ComfortPickers", "EverydayTools", "InventoryTools", "PlanningTools")])
CATALOG_FILES = sorted(
    [CATALOG + name + ".lua" for name in ("CooldownManager", "CooldownManagerData", "BuffReminders", "EverydayTools",
                                          "ForeverTools", "InventoryTools", "LootRolls", "LootWindow", "Navigation",
                                          "PlanningTools")]
    + [p.relative_to(ROOT).as_posix() for p in (ROOT / CATALOG).glob("QualityOfLife*.lua")])
# Calls whose argument (0-based index; None: every argument from the index on) is a tooltip.
TOOLTIP_CALLS = {"Tooltip": 1, "AddTooltip": 2, "ShowTip": (2, None)}
INLINE_CALLS = {"Text": 1, "Description": 1}
TOOLTIP_FIELDS = {"tooltip", "description", "help", "tip", "hint"}
failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def sentences(text):
    """Sentences: a word's end mark followed by more text, or a line break, starts another one."""
    return 1 + len(re.findall(r"(?<=[A-Za-z0-9)\"'])[.!?]\s+\S", text)) + text.strip().count("\n")


def judge(where, text, limit, kind):
    if not text:
        return
    check(len(text) <= limit and sentences(text) == 1,
          "%s: %s of %d characters or more than one sentence (limit %d, one sentence): %r"
          % (where, kind, len(text), limit, text[:140]))


def tokens_of(rel):
    return tool.lex((ROOT / rel).read_bytes().decode("latin-1"))


def args_of(tokens, open_index):
    """Token index ranges of a call's arguments; open_index is its '('."""
    depth, start, ranges = 0, open_index + 1, []
    for k in range(open_index, len(tokens)):
        t = tokens[k]
        if t.op("(", "{", "["):
            depth += 1
        elif t.op(")", "}", "]"):
            depth -= 1
            if depth == 0:
                if k > start:
                    ranges.append((start, k))
                return ranges
        elif depth == 1 and t.op(","):
            ranges.append((start, k))
            start = k + 1
    return ranges


def texts_in(tokens, start, end, constants):
    """The texts an expression can show: each run of literals joined by '..', and named constants."""
    out, k = [], start
    while k < end:
        t = tokens[k]
        if t.kind == "str":
            text = t.value
            while k + 2 < end and tokens[k + 1].op("..") and tokens[k + 2].kind == "str":
                text += tokens[k + 2].value
                k += 2
            out.append(text)
        elif t.kind == "name" and t.value in constants and not tokens[k - 1].op("."):
            out.append(constants[t.value])
        k += 1
    return out


def constants_of(tokens):
    """local NAME = "literal" .. "literal" (whole-string constants of a file)."""
    found = {}
    for k in range(len(tokens) - 3):
        if tokens[k].kw("local") and tokens[k + 1].kind == "name" and tokens[k + 2].op("=") \
                and tokens[k + 3].kind == "str":
            texts = texts_in(tokens, k + 3, min(len(tokens) - 1, k + 44), {})
            found[tokens[k + 1].value] = texts[0]
    return found


def expression_end(tokens, k):
    """End of a field value or assignment right side starting at k."""
    depth = 0
    while k < len(tokens):
        t = tokens[k]
        if t.op("(", "{", "["):
            depth += 1
        elif t.op(")", "}", "]"):
            if depth == 0:
                return k
            depth -= 1
        elif depth == 0 and (t.op(",", ";") or t.kw("local", "end", "return", "if", "for", "function")
                             or t.kind == "eof"):
            return k
        elif depth == 0 and t.kind == "name" and k + 1 < len(tokens) and tokens[k + 1].op("=") \
                and not tokens[k - 1].op(".", "and", "or", "..", "=", "(", "{", ","):
            return k
        k += 1
    return k


def scan(rel, catalog):
    tokens = tokens_of(rel)
    constants = constants_of(tokens)
    for k, t in enumerate(tokens):
        if t.kind != "name" or not tokens[k + 1].op("("):
            if t.kind == "name" and t.value in TOOLTIP_FIELDS and tokens[k + 1].op("=") \
                    and not tokens[k + 2].op("="):
                if t.value in ("description", "help") and not catalog and "PopoverFields" not in rel:
                    continue
                end = expression_end(tokens, k + 2)
                for text in texts_in(tokens, k + 2, end, constants):
                    judge("%s:%d %s" % (rel, t.line, t.value), text, TOOLTIP_MAX, "tooltip")
            continue
        name = t.value
        owner = tokens[k - 1].op(".", ":") and tokens[k - 2].value or None
        ranges = args_of(tokens, k + 1)
        if name in TOOLTIP_CALLS:
            spec_ = TOOLTIP_CALLS[name]
            first, last = (spec_, spec_) if isinstance(spec_, int) else spec_
            for index, (a, b) in enumerate(ranges):
                if index >= first and (last is None or index <= last):
                    for text in texts_in(tokens, a, b, constants):
                        judge("%s:%d %s" % (rel, t.line, name), text, TOOLTIP_MAX, "tooltip")
        elif name in INLINE_CALLS and owner == "P" and not catalog and len(ranges) > 1:
            a, b = ranges[1]
            texts = texts_in(tokens, a, b, constants)
            # A description fed from a table or a parameter is a section paragraph helper.
            check(texts or name != "Description", "%s:%d P.Description shows a computed paragraph" % (rel, t.line))
            for text in texts:
                judge("%s:%d P.%s" % (rel, t.line, name), text, INLINE_MAX, "inline hint")
        elif name == "Help" and owner == "P" and not catalog:
            failures.append("%s:%d P.Help builds a summary-and-details paragraph" % (rel, t.line))
        elif name == "Module" and catalog and owner is None and len(ranges) > 2:
            # The tool catalogs' local Module(id, title, description, ...).
            a, b = ranges[2]
            for text in texts_in(tokens, a, b, constants):
                judge("%s:%d description" % (rel, t.line), text, TOOLTIP_MAX, "tooltip")


def table_values(tokens, name):
    """String values of `local NAME = { key = value, ... }` (values may be constants or literal joins)."""
    for k in range(len(tokens) - 3):
        if tokens[k].kind == "name" and tokens[k].value == name and tokens[k + 1].op("=") and tokens[k + 2].op("{"):
            values, j, depth = {}, k + 3, 1
            while depth > 0:
                t = tokens[j]
                if t.op("{", "(", "["):
                    depth += 1
                elif t.op("}", ")", "]"):
                    depth -= 1
                elif depth == 1 and t.kind == "name" and tokens[j + 1].op("="):
                    end = expression_end(tokens, j + 2)
                    values[t.value] = (t.line, texts_in(tokens, j + 2, end, {}))
                    j = end - 1
                elif depth == 1 and t.op("[") and tokens[j + 1].kind == "str" and tokens[j + 2].op("]"):
                    end = expression_end(tokens, j + 4)
                    values[tokens[j + 1].value] = (t.line, texts_in(tokens, j + 4, end, {}))
                    j = end - 1
                j += 1
            return values
    return None


def first_sections():
    """First section of every Quality of Life feature group, per alternative list."""
    firsts, groups = set(), 0
    for rel in [OPTIONS + "QualityOfLife/QualityOfLifeCatalog.lua", OPTIONS + "QualityOfLife/QualityOfLifeComfort.lua",
                OPTIONS + "EverydayTools.lua", OPTIONS + "InventoryTools.lua", OPTIONS + "PlanningTools.lua"]:
        path = ROOT / rel
        if not path.is_file():
            continue
        tokens = tokens_of(rel)
        for k, t in enumerate(tokens):
            if t.kind == "name" and t.value == "sections" and tokens[k + 1].op("="):
                groups += 1
                end = expression_end(tokens, k + 2)
                for j in range(k + 2, end):
                    if tokens[j].op("{") and tokens[j + 1].kind == "str":
                        firsts.add(tokens[j + 1].value)
    return firsts, groups


def accordion_display():
    """P.RuleSection and the module card body draw no paragraph under the section header."""
    source = (ROOT / "MSUF_Suite_Options/Menu/Controls.lua").read_text(encoding="utf-8").replace("\r\n", "\n")
    for label, pattern in (("P.RuleSection", r"\nfunction P\.RuleSection\(.*?\nend\n"),
                           ("module card body", r"\nlocal function ModuleBody\(.*?\nend\n")):
        match = re.search(pattern, source, re.S)
        check(match is not None, "Menu/Controls.lua: %s is missing" % label)
        if match:
            body = match.group(0)
            check("P.Description(" not in body and "opts.help" not in body and ".description" not in body,
                  "Menu/Controls.lua: %s draws a paragraph under the section header" % label)


def qol_help():
    rel = OPTIONS + "QualityOfLife/QualityOfLifeHelp.lua"
    values = table_values(tokens_of(rel), "HELP")
    check(values is not None, rel + ": the HELP table is missing")
    firsts, groups = first_sections()
    check(groups > 80, "the Quality of Life scan found only %d feature groups" % groups)
    for key, (line, texts) in sorted((values or {}).items()):
        check(key in firsts, "%s:%d help %r belongs to no feature's first section, so it is never shown alone"
              % (rel, line, key))
        for text in texts:
            judge("%s:%d %s" % (rel, line, key), text, TOOLTIP_MAX, "tooltip")


def main():
    accordion_display()
    qol_help()
    for rel in PAGE_FILES:
        if (ROOT / rel).is_file():
            scan(rel, False)
    for rel in CATALOG_FILES:
        if (ROOT / rel).is_file():
            scan(rel, True)
    for rel, name in ((OPTIONS + "CooldownManager/CooldownManager.lua", "CLEAR_TIPS"),
                      (OPTIONS + "CooldownManager/CooldownManager.lua", "BLIZZARD_TIPS")):
        values = table_values(tokens_of(rel), name)
        for key, (line, texts) in (values or {}).items():
            for text in texts:
                judge("%s:%d %s" % (rel, line, name), text, TOOLTIP_MAX, "tooltip")
    if failures:
        print("\n".join(failures))
        print("accordion help: %d findings" % len(failures))
        return 1
    print("accordion help: %d page files and %d catalogs show no paragraph, hints <= %d, tooltips <= %d characters"
          % (len(PAGE_FILES), len(CATALOG_FILES), INLINE_MAX, TOOLTIP_MAX))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
