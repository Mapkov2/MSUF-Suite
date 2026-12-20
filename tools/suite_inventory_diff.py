"""Gate the Suite surface against a tracked, history-independent snapshot.

Default: check tools/suite_inventory_baseline.json and its reviewed allowlist.
--diff lists all removals/additions. --freeze REV writes a new snapshot from git.
--verify-baseline re-extracts its commit when available (otherwise reports SKIP).
The legacy BEFORE_ROOT [AFTER_ROOT] --client both comparison is also supported.
See suite_inventory.md for extraction boundaries and evidence requirements.
"""

import argparse
import contextlib
from datetime import date
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile

from suite_inventory_source import source_inventory
import suite_locale_tool as locale

ROOT = Path(__file__).resolve().parents[1]
HERE = Path(__file__).resolve().parent
BASELINE = HERE / "suite_inventory_baseline.json"
ALLOWLIST = HERE / "suite_inventory_allowlist.json"
VERSION = 1
CATEGORIES = ("modules", "module_metadata", "module_traits", "rules", "defaults", "choices", "labels", "sections",
              "rule_metadata", "rule_traits", "slash", "bindings", "locale", "movers", "saved_variables", "exports")
CLIENTS = ("retail", "forever")
LUA = r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe"


def item(*parts):
    return json.dumps(parts, ensure_ascii=False, separators=(",", ":"))


def catalog(root, client):
    run = subprocess.run([os.environ.get("MSUF_LUA51", LUA), str(HERE / "suite_inventory_catalog.lua"),
                          str(root), client], capture_output=True, timeout=30)
    if run.returncode or run.stderr:
        raise ValueError("catalog extraction failed: " + run.stderr.decode("utf-8", "replace").strip())
    rows = [json.loads(line) for line in run.stdout.decode("utf-8").splitlines()]
    if not rows or not any(row[0] == "rules" for row in rows):
        raise ValueError("catalog extraction returned no rules")
    return rows


def english_keys(root):
    """The English keys `suite_locale_tool.py extract` finds, without its
    translation coverage (which would read sibling checkouts)."""
    english = set(locale.Extractor(root).run().found)
    english.update(text for text, _ in locale.skin_strings(root) if locale.is_translatable(text))
    return english


def extract(root, clients=CLIENTS):
    inventory = {name: set() for name in CATEGORIES}
    constants = {}
    for client in clients:
        rows = catalog(root, client)
        for category, *parts in rows:
            if category == "constants":
                constants[parts[0]] = parts[1]
            else:
                inventory[category].add(item(*parts))
    source_inventory(root, inventory, constants)
    # Start the expensive locale pass only after both structural scans succeed.
    inventory["locale"].update(english_keys(root))
    return inventory


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True)


@contextlib.contextmanager
def revision_tree(root, revision):
    """Extract only regular addon sources to a private temporary directory."""
    run = git(root, "archive", "--format=tar", revision)
    if run.returncode:
        raise ValueError("cannot archive revision " + revision)
    with tempfile.TemporaryDirectory(prefix="suite-inventory-") as folder:
        destination = Path(folder)
        with tarfile.open(fileobj=io.BytesIO(run.stdout)) as archive:
            for member in archive:
                path = Path(member.name)
                if (not member.isfile() or path.is_absolute() or ".." in path.parts
                        or not path.parts[0].startswith("MSUF_Suite")
                        or path.suffix not in (".lua", ".toc", ".xml") or "Libs" in path.parts):
                    continue
                target = destination / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(archive.extractfile(member).read())
        yield destination


def snapshot(root, revision):
    commit = git(root, "rev-parse", "--verify", revision + "^{commit}")
    if commit.returncode:
        raise ValueError("unknown baseline revision " + revision)
    resolved = commit.stdout.decode().strip()
    with revision_tree(root, resolved) as tree:
        inventory = extract(tree)
    return {"version": VERSION, "revision": resolved,
            "items": {key: sorted(inventory[key]) for key in CATEGORIES}}


def read_snapshot(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("version") != VERSION or not re.fullmatch(r"[0-9a-f]{40}", data.get("revision", "")):
        raise ValueError("invalid baseline metadata")
    if set(data.get("items", {})) != set(CATEGORIES):
        raise ValueError("baseline categories are incomplete")
    for name, values in data["items"].items():
        if not isinstance(values, list) or not all(isinstance(v, str) for v in values):
            raise ValueError("invalid baseline category " + name)
        if not values or values != sorted(set(values)):
            raise ValueError("empty, duplicated or unsorted baseline category " + name)
    return data


def structured_rows(items, size):
    for item in items:
        try:
            row = json.loads(item)
        except json.JSONDecodeError:
            continue
        if isinstance(row, list) and len(row) == size and isinstance(row[0], str):
            yield item, row


def keyed_rows(items, size, key_size):
    rows = {}
    for _, row in structured_rows(items, size):
        key = tuple(row[:key_size])
        if all(isinstance(part, str) for part in key):
            rows[key] = row if key not in rows else None
    return rows


def choice_ids(items):
    rows = {}
    for _, (owner, index, _) in structured_rows(items, 3):
        if type(index) is int:
            rows.setdefault(owner, []).append(index)
    return rows


def appended_choices(removed, added, current):
    limits = keyed_rows(current["rule_metadata"], 7, 1)
    previous_choices_lost = choice_ids(removed["choices"])
    new_choices = choice_ids(added["choices"])
    for item, old in structured_rows(removed["rule_metadata"], 7):
        owner = old[0]
        new = limits.get((owner,))
        if not new or old[1] != "choice" or old[:4] != new[:4] or old[5:] != new[5:]:
            continue
        old_max, new_max = old[4], new[4]
        indexes = new_choices.get(owner)
        if (type(old_max) is int and type(new_max) is int and indexes and owner not in previous_choices_lost
                and len(indexes) == len(set(indexes)) == new_max - old_max
                and min(indexes) == old_max + 1 and max(indexes) == new_max):
            yield item


def required_choices(value):
    if not isinstance(value, list) or len(value) != 2:
        return None
    key, values = value
    if not (isinstance(key, list) and len(key) == 2 and key[0] == "key" and isinstance(key[1], str)
            and isinstance(values, list) and len(values) == 2 and values[0] == "values"
            and isinstance(values[1], list)):
        return None
    indexes = set()
    for choice in values[1]:
        if not (isinstance(choice, list) and len(choice) == 2 and type(choice[0]) is int
                and choice[0] > 0 and choice[1] is True and choice[0] not in indexes):
            return None
        indexes.add(choice[0])
    return key[1], indexes


def extended_visibility_links(removed, current):
    links = keyed_rows(current["rule_traits"], 3, 2)
    choices = choice_ids(current["choices"])
    for item, (owner, trait, value) in structured_rows(removed["rule_traits"], 3):
        if trait != "requiresChoice":
            continue
        new = links.get((owner, trait))
        old_requirement, new_requirement = required_choices(value), new and required_choices(new[2])
        if not old_requirement or not new_requirement:
            continue
        target, old_indexes = old_requirement
        new_target, new_indexes = new_requirement
        target_rule = owner.rpartition(".")[0] + "." + target
        if target == new_target and old_indexes < new_indexes <= set(choices.get(target_rule, ())):
            yield item


# Reviewed catalog replacements use the exact old and new row suffixes and
# enumerate their owners. A repeated title on another setting is not evidence.
REPLACEMENT_SIZES = {"labels": 2, "sections": 3, "defaults": 3, "rule_metadata": 7,
                     "choices": 3, "rule_traits": 3}


def check_indexed_replacement(category, old, new, owners, after, removed, indexes):
    # A renamed choice retains its numeric ID. Moving a color's edit switch
    # retains both settings, even if the color can now be edited directly.
    choice = category == "choices"
    if choice:
        if (type(old[0]) is not int or type(new[0]) is not int or old[0] != new[0]
                or not isinstance(new[1], str) or not new[1].strip()):
            raise ValueError("choice ID changed or label missing")
    elif (old[0] != "enableKey" or new[0] != "enableKey" or not isinstance(old[1], str)
          or new[1] is not None and not isinstance(new[1], str)):
        raise ValueError("expected a color enableKey change")
    if category not in indexes:
        rows = {}
        for _, row in structured_rows(after[category], 3):
            if (choice and type(row[1]) is int) or (not choice and row[1] == "enableKey"):
                rows.setdefault((row[0], row[1]), []).append(row[2])
        indexes[category] = rows
    if not choice and "color_kinds" not in indexes:
        indexes["color_kinds"] = {row[0]: row[1] for _, row in structured_rows(after["rule_metadata"], 7)}
    matches = set()
    for owner in owners:
        key = item(owner, *old)
        actual = indexes[category].get((owner, old[0]), [])
        expected = [] if new[1] is None else [new[1]]
        if key not in removed or item(owner) not in after["rules"] or actual != expected:
            raise ValueError("stale or incorrect indexed replacement for " + owner)
        if not choice:
            kinds = indexes["color_kinds"]
            module = owner.rpartition(".")[0]
            if kinds.get(owner) != "color" or any(kinds.get(module + "." + switch) != "boolean"
                                                  for switch in (old[1], new[1]) if switch is not None):
                raise ValueError("missing color or switch for " + owner)
        matches.add(key)
    return matches


def replacement_items(entry, removed, after, indexes):
    category, previous = entry["category"], entry["item"]
    replacement = entry.get("replacement")
    movers = entry.get("movers", [])
    if not isinstance(replacement, str) or not replacement.strip() or "*" in previous or "*" in replacement:
        raise ValueError("replacement must be literal and nonempty")
    if not isinstance(movers, list) or not all(isinstance(m, str) and m in after["movers"] for m in movers):
        raise ValueError("replacement mover is absent")
    if category == "locale":
        if "owners" in entry or previous not in removed or replacement not in after["locale"]:
            raise ValueError("stale locale change or missing English replacement")
        return {previous}

    size = REPLACEMENT_SIZES.get(category)
    owners = entry.get("owners")
    if (not size or not isinstance(owners, list) or not owners
            or not all(isinstance(key, str) and key and "*" not in key for key in owners)
            or len(owners) != len(set(owners))):
        raise ValueError("replacement needs unique literal catalog owners")
    old, new = json.loads(previous), json.loads(replacement)
    if not all(isinstance(row, list) and len(row) == size - 1 for row in (old, new)):
        raise ValueError("invalid catalog replacement shape")
    if category in ("choices", "rule_traits"):
        return check_indexed_replacement(category, old, new, owners, after, removed, indexes)
    if category in ("labels", "sections"):
        if old[:-1] != new[:-1] or not isinstance(new[-1], str) or not new[-1].strip():
            raise ValueError("renaming text cannot change its section or erase the title")
    elif category == "defaults":
        if old[0] != new[0] or type(old[1]) is not type(new[1]):
            raise ValueError("default type changed")
    elif (old[1] is not False or new[1] is not True or old[0] != "number"
          or item(*old[:1], *old[2:]) != item(*new[:1], *new[2:]) or len(movers) != 1):
        raise ValueError("only a move to Edit Mode with the same limits is supported")

    if category not in indexes:
        indexes[category] = keyed_rows(after[category], size, 1)
    matches = set()
    for owner in owners:
        kind = "rules" if "." in owner else "modules"
        key = item(owner, *old)
        actual = indexes[category].get((owner,))
        if key not in removed or item(owner) not in after[kind] or not actual or item(*actual[1:]) != replacement:
            raise ValueError("stale or incorrect replacement for " + owner)
        if category == "rule_metadata":
            module = owner.partition(":")[2].partition(".")[0]
            if not module or not movers[0].startswith("MSUFSuite." + module + ":"):
                raise ValueError("Edit Mode mover belongs to another module")
        matches.add(key)
    return matches


def compare(before, after, allowlist):
    removed = {name: set(before[name]) - set(after[name]) for name in CATEGORIES}
    added = {name: set(after[name]) - set(before[name]) for name in CATEGORIES}
    covered = {name: set() for name in CATEGORIES}
    problems = []
    if not isinstance(allowlist, dict) or not isinstance(allowlist.get("removed"), list):
        return removed, added, covered, ["invalid allowlist: expected removed array"]
    indexes = {}
    for index, entry in enumerate(allowlist["removed"], 1):
        label = "allowlist entry %d" % index
        if not isinstance(entry, dict):
            problems.append(label + " is not an object")
            continue
        category, pattern = entry.get("category"), entry.get("item")
        # A pattern of only wildcards would exempt a whole category.
        valid = category in CATEGORIES and isinstance(pattern, str) and bool(pattern.replace("*", "").strip())
        valid = valid and entry.get("basis") in ("migration", "owner", "dead", "moved")
        valid = valid and all(isinstance(entry.get(k), str) and entry[k].strip()
                              for k in ("evidence", "reason", "date"))
        try:
            valid = valid and date.fromisoformat(entry["date"]).isoformat() == entry["date"]
        except (KeyError, ValueError, TypeError):
            valid = False
        if not valid:
            problems.append(label + " has invalid category, item, basis, evidence, reason or date")
            continue
        if any(key in entry for key in ("replacement", "owners", "movers")):
            try:
                matches = replacement_items(entry, removed[category], after, indexes)
            except ValueError as error:
                problems.append(label + ": " + str(error))
                continue
        elif "*" in pattern:
            # Literal items include JSON brackets; only '*' is a wildcard.
            expression = "^" + re.escape(pattern).replace(r"\*", ".*") + "$"
            matches = {value for value in removed[category] if re.fullmatch(expression, value, re.S)}
        else:
            matches = {pattern} & removed[category]
        if not matches:
            problems.append(label + " is stale: " + category + " " + pattern)
        covered[category].update(matches)
    # These replacements retain every old choice or visibility condition.
    # Explicit historical exceptions still take precedence and stay auditable.
    for name, extensions in {
        "rule_metadata": appended_choices(removed, added, after),
        "rule_traits": extended_visibility_links(removed, after),
    }.items():
        removed[name].difference_update(set(extensions) - covered[name])
    for name in CATEGORIES:
        problems.extend("unapproved removal: " + name + " " + value for value in sorted(removed[name] - covered[name]))
    return removed, added, covered, problems


def count(inventory):
    return sum(map(len, inventory.values()))


def check(before, after, allowlist, revision, verbose=False):
    removed, added, covered, problems = compare(before, after, allowlist)
    if verbose:
        for category in CATEGORIES:
            for value in sorted(removed[category]):
                print("- %s %s [%s]" % (category, value, "allowed" if value in covered[category] else "OPEN"))
            for value in sorted(added[category]):
                print("+ %s %s" % (category, value))
    for problem in problems:
        print("FAIL " + problem)
    print("feature inventory (baseline %s, %d items): %d removed (%d allowlisted, %d open), "
          "%d added, %d problems" % (revision[:7], count(before), count(removed), count(covered),
                                     count(removed) - count(covered), count(added), len(problems)))
    return 1 if problems else 0


def load_allowlist(path):
    return json.loads(path.read_text(encoding="utf-8"))


def freeze(args):
    """Write a new snapshot, but only when it still passes with the reviewed
    exceptions: advancing the baseline must never hide a loss or leave a stale
    exception behind."""
    data = snapshot(args.root, args.freeze)
    summary = io.StringIO()
    with contextlib.redirect_stdout(summary):
        status = check(data["items"], extract(args.root), load_allowlist(args.allowlist), data["revision"])
    if status and not args.accept_problems:
        print(summary.getvalue().rstrip())
        print("FAIL feature inventory: baseline %s not written; review the problems above, update the "
              "allowlist or pass --accept-problems" % data["revision"][:7])
        return 1
    args.baseline.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n",
                             encoding="utf-8", newline="\n")
    print("frozen baseline %s: %d items" % (data["revision"], count(data["items"])))
    print(summary.getvalue().rstrip())
    return status


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", nargs="?", type=Path)
    parser.add_argument("after", nargs="?", type=Path)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--baseline", type=Path, default=BASELINE)
    parser.add_argument("--allowlist", type=Path, default=ALLOWLIST)
    parser.add_argument("--client", choices=(*CLIENTS, "both"), default="both")
    parser.add_argument("--diff", action="store_true")
    parser.add_argument("--accept-problems", action="store_true",
                        help="with --freeze: write the snapshot although the check reports problems")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--freeze", metavar="REV")
    modes.add_argument("--verify-baseline", action="store_true")
    args = parser.parse_args(argv)
    try:
        if args.freeze:
            return freeze(args)
        if args.before:
            if args.verify_baseline:
                raise ValueError("--verify-baseline requires the frozen snapshot")
            clients = CLIENTS if args.client == "both" else (args.client,)
            before, revision = extract(args.before, clients), "checkout"
            after = extract(args.after or args.root, clients)
            return check(before, after, {"removed": []}, revision, True)
        data = read_snapshot(args.baseline)
        if args.verify_baseline:
            if git(args.root, "cat-file", "-e", data["revision"] + "^{commit}").returncode:
                print("SKIP baseline verification: commit unavailable; frozen gate still works")
                return 0
            if snapshot(args.root, data["revision"]) != data:
                raise ValueError("frozen baseline differs from its commit")
            print("verified frozen baseline " + data["revision"])
            return 0
        if args.client != "both":
            raise ValueError("the frozen gate always checks both clients")
        return check(data["items"], extract(args.root), load_allowlist(args.allowlist), data["revision"], args.diff)
    except (OSError, ValueError, SyntaxError, subprocess.SubprocessError) as error:
        print("FAIL feature inventory: " + str(error))
        return 1


if __name__ == "__main__":
    # Item text is UTF-8; a legacy console code page must not turn a loss
    # report into an encoding failure.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
