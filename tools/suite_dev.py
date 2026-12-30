"""Read the Suite's actual offline catalog and manifests. No addon or SavedVariables writes."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
from graphlib import CycleError, TopologicalSorter
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from quality_ratchet import strip_source

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
CLIENTS = ("retail", "forever")
ALIASES = {"cooldownmanager": "cdm", "qualityoflife": "qol", "actionbars": "actionbars",
           "buffreminders": "buff_reminders", "damagemeter": "damage_meter",
           "adventureplanner": "adventure_planner", "characterpanel": "character",
           "tooltips": "tooltip", "datatexts": "datatexts", "skinning": "skin", "appearance": "skin"}
INTEGRATION = ("profile_rename", "profile_workbench_host", "profile_variants_host", "host_api_v2",
               "search_alive", "search_complete", "chat_homes", "chat_registry", "menu_ownership",
               "cdm_inspection_context")
SHARED = {"MSUF_Suite", "MSUF_Suite_Modules", "MSUF_Suite_Options", "MSUF_Suite_EditorContent"}
# This cross-module contract has no module prefix for module_tests to match.
FEATURES_122 = {
    "MSUF_Suite/Core/Platform.lua", "MSUF_Suite/Core/InventoryLists.lua", "MSUF_Suite_Chat/Notices.lua",
    "MSUF_Suite_Bags/GridHold.lua", "MSUF_Suite_Bags/BankItemLevel.lua", "MSUF_Suite_Bags/ItemActions.lua",
    "MSUF_Suite_Skin/Adapters/SkillRanks.lua", "MSUF_Suite_Skin/Adapters/RecipeBrowser.lua",
}


def catalog(client):
    import run_suite_tests as runner
    proc = subprocess.run([runner.LUA, TOOLS / "suite_inventory_catalog.lua", ROOT, client, "--dev-index"],
                          cwd=ROOT, capture_output=True, encoding="utf-8")
    if proc.returncode:
        raise ValueError(proc.stderr or proc.stdout)
    result = {}
    for line in proc.stdout.splitlines():
        key, addon, page, follows, owner, settings = json.loads(line)
        if key in result:
            raise ValueError("Duplicate module: " + key)
        result[key] = dict(addon=addon, page=page, follows=follows, catalog="MSUF_Suite/" + owner, settings=settings)
    if not result:
        raise ValueError("No Suite modules found")
    return result


def dependencies(text):
    required, optional = set(), set()
    for key, names in re.findall(r"^##\s*(Dependencies|RequiredDeps|OptionalDeps)\s*:\s*([^\r\n]*)", text, re.I | re.M):
        dest = optional if key.lower() == "optionaldeps" else required
        dest.update(re.split(r"[,\s]+", names.strip()) if names.strip() else [])
    return sorted(required), sorted(optional)


def manifests():
    output = {}
    for toc in sorted(ROOT.glob("MSUF_Suite*/MSUF_Suite*_Mainline.toc")):
        required, optional = dependencies(toc.read_text(encoding="utf-8-sig"))
        output[toc.parent.name] = dict(required=required, optional=optional, toc=toc.relative_to(ROOT).as_posix())
    if not output:
        raise ValueError("Missing Suite manifests")
    return output


def reverse(graph, key):
    return sorted(k for k, deps in graph.items() if key in deps)


def owner_sources(addon, editor):
    """Report direct bridge references only. Dynamic lookups need manual review."""
    folders = [ROOT / addon] if addon not in SHARED else []
    if editor:
        folders.append(editor)
    methods, data = set(), []
    for folder in folders:
        for path in sorted(folder.rglob("*.lua")):
            if "Libs" in path.parts or "Locales" in path.parts:
                continue
            if editor and editor in path.parents and ("Registry" in path.name or "Homes" in path.name):
                data.append(path.relative_to(ROOT).as_posix())
            source = path.read_text(encoding="utf-8-sig")
            if "HostBridge" in source:
                code, _ = strip_source(source)
                methods.update(re.findall(r"\bHostBridge[.:](\w+)", code))
    return dict(editor_data=data, direct_host_bridge=sorted(methods))


def module_info(name, modules, tocs):
    ids = [key for key in modules if key.lower() == name.lower()]
    if not ids:
        raise ValueError("Unknown module " + name + ". Run 'suite_dev.py list' for catalog IDs.")
    key = ids[0]
    spec = modules[key]
    addon = spec["addon"]
    info = tocs[addon]
    editors = ROOT / "MSUF_Suite_Options/Pages"
    page = (spec["page"].removeprefix("suite_") or key).lower()
    editor = next((p for p in editors.iterdir() if p.name.lower() == page and p.is_dir()), None)
    tests = module_tests(key, modules)
    return dict(module=key, catalog=spec["catalog"], addon=addon, toc=info["toc"],
                page=spec["page"] or None, editor=editor.relative_to(ROOT).as_posix() if editor else None,
                settings=len(spec["settings"]), required=info["required"], optional=info["optional"],
                required_by=reverse({k: v["required"] for k, v in tocs.items()}, addon),
                follows=spec["follows"] or None,
                followers=sorted(k for k, v in modules.items() if v["follows"] == key),
                tests=sorted(tests), **owner_sources(addon, editor))


def inspect_setting(name, modules):
    # Keys may contain dots. Match the complete identifier or an unqualified key.
    name = name.removeprefix("msufsuite.")
    matches = []
    for key, spec in sorted(modules.items()):
        for field, section, label in spec["settings"]:
            if name in (field, key + "." + field):
                matches.append(dict(module=key, key=field, label=label, section=section,
                                    page=spec["page"] or None, catalog=spec["catalog"], addon=spec["addon"]))
    if not matches:
        raise ValueError("Unknown current catalog setting: " + name)
    # Textual references supplement the executed catalog; generated keys need not occur literally.
    terms = sorted({row["key"] for row in matches})
    refs = []
    if len(matches) == 1:
        pattern = re.compile(r"(?<!\w)" + re.escape(terms[0]) + r"(?!\w)")
        for folder in sorted(ROOT.glob("MSUF_Suite*")):
            if folder.is_dir() and not folder.is_symlink() and not folder.is_junction():
                for path in sorted(folder.rglob("*.lua")):
                    if {"Locales", "Libs"} & set(path.parts) or path.name == "SearchWords.lua":
                        continue
                    src = path.read_text(encoding="utf-8-sig")
                    found = pattern.search(src)
                    if found:
                        refs.append(path.relative_to(ROOT).as_posix() + ":" + str(src.count("\n", 0, found.start()) + 1))
    return dict(matches=matches, literal_references=refs)


def changed_files(repo=ROOT):
    def names(*args):
        data = subprocess.check_output(["git", "-C", repo, *args])
        return {os.fsdecode(p) for p in data.split(b"\0") if p}
    return sorted(names("diff", "--no-renames", "--name-only", "-z", "HEAD", "--") |
                  names("ls-files", "-z", "--others", "--exclude-standard"))


@lru_cache(maxsize=1)
def contracts():
    import run_suite_tests as runner
    return {f.name for f in (TOOLS / "tests").glob("suite_*")
            if f.suffix in (".lua", ".py") and f.name not in runner.HELPERS}


def module_tests(key, modules):
    spec = modules[key]
    terms = {key.lower(), spec["page"].removeprefix("suite_").lower(),
             spec["addon"].removeprefix("MSUF_Suite_").lower()}
    prefixes = {ALIASES.get(term, term) for term in terms if term and term not in ("modules", "msuf_suite")}
    prefixes.update(term for term in terms if term in ("tooltips", "characterpanel"))
    return {test for test in contracts() if any(test.startswith("suite_" + prefix + "_") for prefix in prefixes)}


def impacted(paths, modules):
    # Direct owners + transitive spec.follows consumers. Shared files also need integration.
    ids, tests, shared = set(), set(), set()
    available = contracts()
    for path in paths:
        if path in FEATURES_122:
            tests.add("suite_122_module_features_contract.lua")
        if path == "MSUF_Suite/Core/Platform.lua":
            tests.update({"suite_platform_contract.lua", "suite_nameplates_122_ptr_contract.lua"})
        if path.startswith("tools/tests/") and Path(path).name in available:
            tests.add(Path(path).name)
            continue
        addon = path.split("/")[0]
        if not path.startswith("MSUF_Suite") and not path.startswith("tools/"):
            continue
        pages = path.split("/")
        matches = {key for key, spec in modules.items() if spec["catalog"] == path
                   or (addon not in SHARED and spec["addon"] == addon)
                   or (len(pages) >= 4 and pages[:2] == ["MSUF_Suite_Options", "Pages"]
                       and (spec["page"] or "suite_" + key).lower() == "suite_" + pages[2].lower())}
        ids.update(matches)
        if not matches or path.endswith(".toc") or path.startswith("MSUF_Suite/Core/Catalog/"):
            shared.add(path)
        # Skin adapters also have structural checks outside the individual pages.
        if path.startswith("MSUF_Suite_Skin"):
            tests.update({"suite_skin_structure_contract.lua", "suite_skin_profile_names_contract.lua"})
    while True:
        follow = {k for k, v in modules.items() if v["follows"] in ids}
        if follow <= ids:
            break
        ids.update(follow)
    for key in ids:
        tests.update(module_tests(key, modules))
    return ids, tests, shared


def high_arity(source):
    code, _ = strip_source(source)
    for m in re.finditer(r"\bfunction\s*([\w.:]*)\s*\(([^()]*)\)", code):
        count = len([a for a in m[2].split(",") if a.strip()])
        if count > 10:
            yield f"{code.count(chr(10), 0, m.start()) + 1}: {m[1] or '<anonymous>'} has {count} parameters"


def graph_warnings(graph, label):
    try:
        tuple(TopologicalSorter(graph).static_order())
    except CycleError as exc:
        yield label + " cycle: " + " -> ".join(exc.args[1])


def quality(modules, tocs, paths, changed):
    warnings = []
    required = {key: info["required"] for key, info in tocs.items()}
    warnings.extend(graph_warnings(required, "required TOC"))
    for key, info in tocs.items():
        for dep in info["required"]:
            if dep.startswith("MSUF_Suite") and dep not in tocs:
                warnings.append(key + " requires missing " + dep)
    for client, current in modules.items():
        follows = {}
        for key, spec in current.items():
            follows[key] = [spec["follows"]] if spec["follows"] else []
            if not spec["page"] and spec["settings"]:
                warnings.append(f"{client} {key}: settings without a catalog page, verify search coverage")
            if spec["follows"] and spec["follows"] not in current:
                warnings.append(f"{client} {key} follows missing {spec['follows']}")
            for name, count in Counter(row[0] for row in spec["settings"]).items():
                if count > 1:
                    warnings.append(f"{client} {key}.{name}: {count} catalog declarations")
        warnings.extend(graph_warnings(follows, client + " follows"))
    for path in paths:
        if not path.startswith("MSUF_Suite"):
            continue
        file = ROOT / path
        addon = path.split("/")[0]
        if path.endswith(".toc") and path in changed:
            warnings.append(f"{path}: review load order and dependencies ({', '.join(required.get(addon, []))})")
        if path in changed and re.search(r"(?:Registry|Homes)(?:Data)?\.lua$|/Menu/Search[^/]*\.lua$", path):
            warnings.append(f"{path}: compare menu targets and check saved navigation")
        if not path.endswith(".lua") or {"Locales", "Libs"} & set(file.parts):
            continue
        if file.is_file():
            warnings.extend(f"{path}:{finding}" for finding in high_arity(file.read_text(encoding="utf-8-sig")))
        if path in changed and path.startswith(("MSUF_Suite/Core/", "MSUF_Suite_Options/Menu/", "MSUF_Suite_Modules/")):
            if "/Catalog/" not in path:
                warnings.append(f"{path}: shared owner, {len(reverse(required, addon))} direct addon dependents")
    return warnings


def plan(group):
    integration = {"suite_" + part + "_contract.lua" for part in INTEGRATION}
    if group == "tooling":
        return {"suite_dev_contract.py", "suite_inventory_tool_contract.py",
                "suite_quality_ratchet_tool_contract.py"}, False, []
    if group == "integration":
        return integration, True, []
    if group == "core8":
        # Every Suite contract mapped onto the Core 8.0 host (deduplicated, excluding 7.x/6.22-only fixtures).
        return contracts(), True, []
    modules = {key: spec for c in CLIENTS for key, spec in catalog(c).items()}
    if group == "changed":
        import run_suite_tests as runner
        ids, tests, shared = impacted(changed_files(), modules)
        core = changed_files(runner.MSUF_80)
        shared.update("Core 8/" + path for path in core if path.startswith(("MidnightSimpleUnitFrames", "tools/")))
        if not (ids or tests or shared):
            raise ValueError("No Suite source or test changes to check")
        # A scoped selection can never certify a shared change.
        return tests | integration, True, sorted(shared)
    key = next((k for k in modules if k.lower() == group.lower()), None)
    if not key:
        raise ValueError(f"Unknown module {group}. Run 'suite_dev.py list'.")
    tests = module_tests(key, modules)
    if not tests:
        raise ValueError(f"No matching module contracts for {key}. Use verify integration.")
    return tests, False, []


def jobs(runner, names, integration, excluded):
    """Use each contract's real fixture arguments with one explicit development host."""
    if not (runner.MSUF_80 / "tools/tests/client_world.lua").is_file():
        raise ValueError("Missing Core 8 checkout: " + str(runner.MSUF_80))
    available = contracts()
    seen = set()
    for name in sorted(names):
        if name not in available:
            raise ValueError("Unknown contract: " + name)
        test = TOOLS / "tests" / name
        fixed_host = None
        for command in runner.commands(test):
            if str(runner.MSUF_LEGACY) in command or str(runner.BRANCH / "MapkoSkin") in command:
                excluded.add(name + " (historical fixture)")
                continue
            cmd = tuple(str(arg).replace(str(runner.MSUF_70), str(runner.MSUF_80)) for arg in command)
            if not any(str(runner.MSUF_80) in a for a in cmd[2:]):
                if fixed_host is None:
                    fixed_host = runner.MSUF_70.name.encode() in test.read_bytes()
                if fixed_host:
                    excluded.add(name + " (fixed 7.x path)")
                    continue
            if cmd not in seen:
                seen.add(cmd)
                yield name, cmd
    if integration:
        for flavor in runner.FLAVORS:
            name = "client_boot_smoke.lua"
            yield name, (runner.LUA, str(runner.MSUF_80 / "tools/tests" / name), str(runner.MSUF_80), flavor)
        for name, clients in [("profile_workbench_suite_smoke.lua", [None]),
                              ("menu_feature_suite_ownership_smoke.lua", ["Mainline", "Forever"])]:
            for client in clients:
                cmd = [runner.LUA, runner.MSUF_80 / "tools/tests" / name, runner.MSUF_80, ROOT]
                if client:
                    cmd.append(client)
                yield name, tuple(map(str, cmd))


def run_group(runner, group, verbose=False, workers=None):
    try:
        excluded = set()
        names, integration, shared = plan(group)
        cases = list(jobs(runner, names, integration, excluded))
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as exc:
        print("FAIL selection:", exc)
        return 1
    print(f"Core 8.0 / Suite: {len(cases)} scoped cases, {len(shared)} shared or unmapped changes")
    if shared:
        print("Shared changes need the full release checks. First paths:", *shared[:5])
    for reason in sorted(excluded):
        print("Outside development scope:", reason)
    env = dict(os.environ, PYTHONIOENCODING="utf-8", PYTHONDONTWRITEBYTECODE="1",
               MSUF_LUA51=runner.LUA, MSUF_SUITE_TEST_HOST=str(runner.MSUF_80))
    serial_names = getattr(runner, "SERIAL_TIMING_SENSITIVE", set())
    max_workers = runner.default_jobs() if workers is None and hasattr(runner, "default_jobs") else (workers or 1)
    parallel_cases = [(name, cmd) for name, cmd in cases if name not in serial_names]
    serial_cases = [(name, cmd) for name, cmd in cases if name in serial_names]

    def run_one(item):
        return subprocess.run(item[1], cwd=ROOT, capture_output=True, encoding="utf-8", errors="replace", env=env)

    failed = 0
    ordered_results = []
    if max_workers > 1 and len(parallel_cases) > 1:
        with ThreadPoolExecutor(max_workers=min(max_workers, len(parallel_cases))) as pool:
            ordered_results.extend(zip(parallel_cases, pool.map(run_one, parallel_cases)))
    else:
        for item in parallel_cases:
            ordered_results.append((item, run_one(item)))
    for item in serial_cases:
        ordered_results.append((item, run_one(item)))

    for (name, command), result in ordered_results:
        runner.report_case(name, command, result, verbose or group == "integration")
        if result.returncode:
            failed += 1
    print(f"{len(cases) - failed} passed, {failed} failed, {len(excluded)} exclusions")
    return int(bool(failed) or not cases or bool(excluded and group == "integration"))


def report(value, machine):
    if machine:
        print(json.dumps(value, indent=2, ensure_ascii=False))
        return
    for name, info in value.items():
        if isinstance(info, list):
            print(f"{name} ({len(info)})")
            for item in info:
                print("  " + (json.dumps(item, ensure_ascii=False) if isinstance(item, dict) else item))
        else:
            print(f"{name}: {info}")


def route_rows():
    import run_suite_tests as runner
    rows = []
    for flavor in runner.FLAVORS:
        result = subprocess.run([runner.LUA, TOOLS / "suite_menu_routes.lua", ROOT, runner.MSUF_80, flavor],
                                cwd=ROOT, capture_output=True, encoding="utf-8",
                                env=dict(os.environ, MSUF_SUITE_TEST_HOST=str(runner.MSUF_80)))
        if result.returncode:
            raise ValueError(result.stderr or result.stdout)
        lines = result.stdout.split("\n")
        if not any(line.startswith("search\t") for line in lines):
            raise ValueError("Missing search routes on " + flavor)
        for line in lines:
            if line:
                if not line.startswith(("search\t", "chat-home\t", "chat-setting\t")):
                    raise ValueError("Unexpected route output: " + line[:120])
                rows.append(flavor + "\t" + line)
    return sorted(rows)


def routes(args):
    rows = route_rows()
    if args.save:
        with args.save.open("x", encoding="utf-8", newline="\n") as out:
            json.dump(dict(version=1, rows=rows), out, ensure_ascii=False, indent=1)
            out.write("\n")
        report(dict(saved=str(args.save), rows=len(rows)), args.json)
        return
    before = json.loads(args.compare.read_text(encoding="utf-8"))
    if (not isinstance(before, dict) or before.get("version") != 1
            or not isinstance(before.get("rows"), list) or not before["rows"]
            or not all(isinstance(row, str) for row in before["rows"])):
        raise ValueError("Invalid menu snapshot")
    old, new = Counter(before["rows"]), Counter(rows)
    report(dict(scope="advisory only", removed=sorted((old - new).elements()),
                added=sorted((new - old).elements())), args.json)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="machine output for inspection and warnings")
    parser.add_argument("--client", choices=CLIENTS, default="retail", help="catalog used for inspection")
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("list")
    inspect = actions.add_parser("inspect")
    inspect.add_argument("subject", help="module ID or 'setting'")
    inspect.add_argument("key", nargs="?", help="setting name or module.key")
    actions.add_parser("dependencies").add_argument("subject")
    actions.add_parser("quality").add_argument("--all", action="store_true", help="check signatures in all product files")
    route = actions.add_parser("routes", help="compare Core 8 search destinations and Chat placement on both clients")
    group = route.add_mutually_exclusive_group(required=True)
    group.add_argument("--save", type=Path, help="write a new snapshot file")
    group.add_argument("--compare", type=Path, help="show changes against a previous snapshot")
    test = actions.add_parser("test")
    test.add_argument("scope", help="changed or module ID")
    test.add_argument("--plan", action="store_true", help="print selection without running tests")
    verify = actions.add_parser("verify")
    verify.add_argument("scope", choices=["integration"])
    verify.add_argument("--plan", action="store_true")
    args = parser.parse_args()
    if args.action in ("test", "verify"):
        if args.json and not args.plan:
            parser.error("--json for tests requires --plan")
        if args.plan:
            import run_suite_tests as runner
            excluded = set()
            names, integration, shared = plan(args.scope)
            cases = list(jobs(runner, names, integration, excluded))
            selected = sorted({name for name, _ in cases})
            compact = not args.json and len(selected) > 20
            if compact:
                print("Use suite_dev.py --json for all contract names.")
            report(dict(contracts=len(selected) if compact else selected,
                        cases=len(cases), excluded=sorted(excluded), shared_or_unmapped=shared), args.json)
            return int(not cases)
        check = ROOT.parent / "_local_workflows/tools/msuf_check.py"
        if not check.is_file():
            return subprocess.call([sys.executable, "-B", TOOLS / "run_suite_tests.py", "@" + args.scope], cwd=ROOT)
        return subprocess.call([sys.executable, "-B", check, "--workspace", ROOT.parent, "check", "suite",
                                "quick", "--match", "@" + args.scope], cwd=ROOT)
    if args.action == "routes":
        routes(args)
    elif args.action == "quality":
        tocs = manifests()
        changed = set(changed_files())
        paths = set(changed)
        if args.all:
            paths.update(f.relative_to(ROOT).as_posix() for f in ROOT.glob("MSUF_Suite*/**/*.lua"))
        findings = quality({c: catalog(c) for c in CLIENTS}, tocs, paths, changed)
        report(dict(scope="advisory only", warnings=sorted(findings)), args.json)
    else:
        modules = catalog(args.client)
        if args.action == "list":
            result = dict(modules=sorted(modules))
        elif args.action == "inspect" and args.subject == "setting":
            if not args.key:
                parser.error("inspect setting requires a key")
            result = inspect_setting(args.key, modules)
        else:
            if getattr(args, "key", None):
                parser.error("unexpected key for a module")
            result = module_info(args.subject, modules, manifests())
            if args.action == "dependencies":
                del result["tests"]
        report(dict(client=args.client, **result), args.json)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    try:
        sys.exit(main())
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
