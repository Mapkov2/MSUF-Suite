"""Run every Suite contract test with its required arguments.

Usage: python tools/run_suite_tests.py [name-filter | @integration | @changed | @tooling | @<module>] [--verbose]
Exit code 0 only when every selected test passes. After the contracts it runs the
quality ratchet (tools/quality_ratchet.py --check) and prints its one summary line;
a filter selects it with "ratchet". The search words check (tools/search_words/build_search_words.py
--check) runs the same way ("search_words").
"""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BRANCH = ROOT.parent
MSUF_LEGACY = BRANCH / "_repo_backups" / "6.22"
# Development targets 8.0. The full compatibility suite still exercises release fixtures.
MSUF_70 = BRANCH / "MidnightSimpleUnitFrames-7.0"
MSUF_80 = BRANCH / "MidnightSimpleUnitFrames-8.0"
def lua_executable():
    configured = os.environ.get("MSUF_LUA51")
    if configured:
        return configured
    discovered = shutil.which("lua5.1") or shutil.which("lua51")
    if discovered:
        return discovered
    portable = Path(tempfile.gettempdir()) / "msuf-lua51" / "portable" / "lua.exe"
    return str(portable) if portable.is_file() else shutil.which("lua") or "lua"


LUA = lua_executable()
HELPERS = {"suite_test_support.lua", "suite_minimap_harness.lua", "suite_bags_harness.lua",
           "suite_installer_harness.lua", "suite_bh3_state_support.lua",
           "suite_bh3_state_gear_fixture.lua", "suite_bh3_state_inspect_fixture.lua",
           "suite_bh3_state_navigation_fixture.lua", "suite_inventory_tools_fixture.lua", "suite_homes_support.lua"}
# The Suite supports Retail and WoW Forever only (Forever loads the Mainline TOC).
FLAVORS = ("Mainline", "Forever")
EDITOR_MODULES = ("nameplates", "minimap", "bags", "chat", "actionbars", "damageMeter", "skinning", "tooltipAppearance", "dataTexts",
                  "cooldownManager", "buffReminders")
# The HUD page's tabs: one editor registry each (Pages/HUD/HUDRegistry.lua P.HUDRegistryTabs), per client.
HUD_EDITOR_MODULES = {flavor: ("objectives", "announcements", "questProgress", "afkScreen", "planningTools",
                               "hudVisibility", "characterPanel", "xpBar", "lootToastFilter",
                               "skyriding" if flavor == "Mainline" else "flightTimer") for flavor in ("Mainline", "Forever")}
BOTH_CLIENTS = [[flavor] for flavor in FLAVORS]
CLIENTS_80 = [[flavor, str(MSUF_80)] for flavor in FLAVORS]
CLIENTS_70 = CLIENTS_80
CLIENTS_BOTH_HOSTS = CLIENTS_80
DEFAULT_AND_FOREVER = [[], ["Forever"]]
EXTRA = {
    "suite_cdm_homes_contract.lua": CLIENTS_BOTH_HOSTS,
    # The Suite's sections of MSUF 8.0's Miscellaneous page; 7.0 has none.
    # The 3x3 anchor grid on MSUF 7.0's real Menu2.
    # The generic look page (LOOKS-SEAM.md) on the real Menu2 of MSUF 7.0 (Suite column fallback) and 8.0 (core columns).
    # STYLE > Shapes on MSUF 7.0 (no frame shapes) and 8.0 (MSUF's frames row).
    # The All nameplates tab; the six Layout orders need 8.0's core columns.
    # The monitor engine lives in MSUF 7.0's Options addon.
    "suite_menu_setting_rules_contract.lua": CLIENTS_80,
    "suite_look_page_contract.lua": CLIENTS_80,
    "suite_nameplates_looks_page_contract.lua": CLIENTS_80,
    "suite_addon_conflicts_contract.lua": BOTH_CLIENTS,
    "suite_bags_audit_contract.lua": BOTH_CLIENTS,
    "suite_bags_bank_item_level_contract.lua": BOTH_CLIENTS,
    "suite_bags_player_gear_contract.lua": BOTH_CLIENTS,
    "suite_bags_combat_style_contract.lua": BOTH_CLIENTS,
    "suite_bags_workflow_contract.lua": BOTH_CLIENTS,
    "suite_bags_physical_sort_contract.lua": BOTH_CLIENTS,
    "suite_bags_menu_preview_contract.lua": BOTH_CLIENTS,
    "suite_bags_preview_samples_contract.lua": BOTH_CLIENTS,
    "suite_bags_inspector_contract.lua": CLIENTS_70,
    "suite_bags_preview_geometry_contract.lua": CLIENTS_70,
    # The shared preview toolbar (Menu/PreviewToolbar.lua) on MSUF 7.0's real Menu2 widgets.
    # The Suite pages' menu motion through each host's own Menu2 helpers (8.0 is the reference).
    "suite_cdm_shared_place_contract.lua": BOTH_CLIENTS,
    "suite_menu_geometry_contract.lua": CLIENTS_BOTH_HOSTS,
    "suite_buff_reminders_homes_contract.lua": [[]],
    # The shared editor shell (Menu/EditorShell.lua), once per module page that uses it; a module
    # whose page is not ported yet runs on the contract's fixture registry (the generic page).
    "suite_nameplates_homes_contract.lua": CLIENTS_80,
    "suite_nameplates_plate_size_contract.lua": CLIENTS_80,
    "suite_nameplates_shell_contract.lua": CLIENTS_80,
    "suite_editor_shell_contract.lua": [[flavor, str(host), module] for flavor in FLAVORS for host in (MSUF_80,)
                                        for module in EDITOR_MODULES + HUD_EDITOR_MODULES[flavor]],
    "suite_hud_homes_host_contract.lua": CLIENTS_80,
    "suite_skin_registry_contract.lua": CLIENTS_BOTH_HOSTS,
    "suite_tooltips_basics_view_contract.lua": CLIENTS_BOTH_HOSTS,
    # The Tooltips page's look tab (Pages/Appearance/TooltipsLooks.lua on Menu/LookPage.lua).
    "suite_tooltips_looks_contract.lua": CLIENTS_BOTH_HOSTS,
    "suite_minimap_drawer_fade_contract.lua": BOTH_CLIENTS,
    "suite_minimap_farmhud_contract.lua": BOTH_CLIENTS,
    "suite_minimap_looks_contract.lua": [[flavor, str(host)] for host in (MSUF_80,) for flavor in FLAVORS],
    # The Chat page's Looks tab (Pages/Chat/ChatLooks.lua on Menu/LookPage.lua).
    # P.Set steps read "<page>, <setting>: <value>" where the host builds step labels (8.0), the setting name on 7.0.
    # A write's edited marks are part of its undo step: Undo takes them back, Redo brings them again.
    "suite_history_edited_marker_contract.lua": CLIENTS_80,
    "suite_chat_preview_geometry_contract.lua": CLIENTS_70,
    "suite_qol_ux12_contract.lua": BOTH_CLIENTS,
    "suite_history_owner_core_contract.lua": [[str(MSUF_80), flavor, mode]
        for flavor in FLAVORS for mode in ("contract", "overlay-contract")],
    "suite_menu_ownership_contract.lua": BOTH_CLIENTS,
    "suite_menu_lifecycle_budget_contract.lua": BOTH_CLIENTS,
    "suite_menu_closed_state_contract.lua": BOTH_CLIENTS,
    "suite_options_load_budget_contract.lua": BOTH_CLIENTS,
    "suite_skin_collapse_budget_contract.lua": BOTH_CLIENTS,
    "suite_skin_motion_contract.lua": BOTH_CLIENTS,
    "suite_addon_skins_contract.lua": BOTH_CLIENTS,
    "suite_skin_menu_transitions_contract.lua": BOTH_CLIENTS,
    "suite_skin_combat_cold_contract.lua": BOTH_CLIENTS,
    "suite_window_action_combat_contract.lua": BOTH_CLIENTS,
    "suite_skin_game_menu_combat_contract.lua": BOTH_CLIENTS,
    "suite_skin_scroll_motion_contract.lua": BOTH_CLIENTS,
    "suite_skin_surface_ensure_contract.lua": BOTH_CLIENTS,
    "suite_nameplates_aura_colors_contract.lua": [[], ["secret"]],
    "suite_forever_character_contract.lua": [[], ["secret"]],
    "suite_character_combat_skin_contract.lua": BOTH_CLIENTS,
    "suite_hud_contract.lua": DEFAULT_AND_FOREVER,
    "suite_tracker_sources_contract.lua": BOTH_CLIENTS,
    "suite_options_menu_contract.lua": DEFAULT_AND_FOREVER,
    "suite_navigation_contract.lua": [[host, flavor] for host in ("-", str(MSUF_80)) for flavor in FLAVORS],
    "suite_damage_meter_audit_contract.lua": DEFAULT_AND_FOREVER,
    "suite_damage_meter_work_budget_contract.lua": [[], ["recap"], ["hidden"], ["faded"], ["picker"], ["title"]],
    "suite_damage_meter_preview_geometry_contract.lua": CLIENTS_80,
    "suite_options_pages_contract.lua": BOTH_CLIENTS,
    # Every reachable Suite setting has a menu search result (8.0 host, both clients).
    "suite_quest_progress_menu_contract.lua": BOTH_CLIENTS,
    "suite_search_complete_contract.lua": [[flavor, "enUS", str(MSUF_80)] for flavor in FLAVORS],
    # Suite search results stay current while the menu is open and cost nothing in combat (8.0 host).
    "suite_search_alive_contract.lua": [[flavor, str(MSUF_80)] for flavor in FLAVORS],
    "suite_search_words_contract.lua": [[flavor, str(MSUF_80)] for flavor in FLAVORS],
    # Every kick-glow lifecycle/strict case runs in the routine gate.
    # The pandemic window search in German (default) and English.
    "suite_search_findability_contract.lua": [
        [flavor, locale, str(MSUF_80), "conversation"] for flavor in FLAVORS
        for locale in (("enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW")
                       if os.environ.get("MSUF_SUITE_ALL_LOCALES") else ("enUS", "deDE"))
    ],
    # MSUF's real profile store renames with the Suite and skin stores.
    "suite_profile_rename_contract.lua": [[str(host)] for host in (MSUF_80,)],
    # MSUF's real profile workbench reviews and commits Suite profile strings.
    "suite_profile_workbench_host_contract.lua": [[str(host)] for host in (MSUF_80,)],
    # Profile variants through MSUF's real Retail and WoW Forever worlds.
    "suite_profile_variants_host_contract.lua": [[str(host)] for host in (MSUF_80,)],
    # Profile variants from before the tooltip choices, on every way they enter a profile.
    # Host API v2: the current multi-client Menu2 protocol and Suite link files.
    "suite_host_api_v2_contract.lua": [[str(host)] for host in (MSUF_80,)],
    "suite_load_graph_contract.lua": BOTH_CLIENTS,
    "suite_datatexts_preview_geometry_contract.lua": CLIENTS_80,
    "suite_datatexts_security_contract.lua": BOTH_CLIENTS,
    # The Looks tab and the arrangement tiles on the real Menu2 of MSUF 7.0 and 8.0.
    # Icon skins: a recording host, then MSUF 7.0's real skin engine.
    # The locale contract reads the live extraction through the same Python.
    "suite_actionbars_contract.lua": [[], ["native"], ["forever"]],
    "suite_locale_contract.lua": [[sys.executable]],
}


def commands(test):
    if test.suffix == ".py":
        return [[sys.executable, str(test), str(ROOT)]]
    return [[LUA, str(test), str(ROOT)] + extra for extra in EXTRA.get(test.name, [[]])]


# Each variant uses a separate Lua process and constructs its own in-memory editor world.
READ_ONLY_EDITOR_VARIANTS = {
    "suite_editor_shell_contract.lua", "suite_menu_geometry_contract.lua", "suite_menu_ux_contract.lua",
    "suite_nameplates_lazy_tabs_contract.lua", "suite_nameplates_preview_layout_contract.lua",
    "suite_nameplates_search_contract.lua", "suite_options_menu_contract.lua", "suite_search_findability_contract.lua",
}
# Tight wall-clock budget or timing-sensitive contracts run serially after the parallel pool.
SERIAL_TIMING_SENSITIVE = {
    "suite_profile_workbench_contract.lua",
    "suite_installer_flow_contract.lua",
    "suite_longterm_modules_contract.py",
}


def default_jobs():
    return min(6, max(1, os.cpu_count() or 1))


def _suite_env():
    env = dict(os.environ, PYTHONIOENCODING="utf-8", PYTHONDONTWRITEBYTECODE="1")
    # Only suite_dev.run_group selects a development host. Keep every compatibility fixture here.
    env.pop("MSUF_SUITE_TEST_HOST", None)
    return env


def run_commands(test):
    batch = commands(test)
    env = _suite_env()

    def run(command):
        return subprocess.run(command, cwd=ROOT, capture_output=True, encoding="utf-8", errors="replace", env=env)

    if test.name in READ_ONLY_EDITOR_VARIANTS and len(batch) > 1:
        with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
            yield from zip(batch, pool.map(run, batch))
    else:
        for command in batch:
            yield command, run(command)


def execute_batch(items, jobs, env=None):
    """Run (label_name, command) pairs in parallel for safe tests and serially for timing-sensitive ones,
    yielding (label_name, command, CompletedProcess) in deterministic order.
    """
    run_env = _suite_env() if env is None else env

    def run(item):
        return subprocess.run(item[1], cwd=ROOT, capture_output=True, encoding="utf-8", errors="replace", env=run_env)

    parallel = [item for item in items if item[0] not in SERIAL_TIMING_SENSITIVE]
    serial = [item for item in items if item[0] in SERIAL_TIMING_SENSITIVE]
    if jobs > 1 and len(parallel) > 1:
        with ThreadPoolExecutor(max_workers=min(jobs, len(parallel))) as pool:
            for item, result in zip(parallel, pool.map(run, parallel)):
                yield item[0], item[1], result
    else:
        for item in parallel:
            yield item[0], item[1], run(item)
    for item in serial:
        yield item[0], item[1], run(item)


def ratchet_path():
    # Resolved from ROOT at call time, so a contract that points ROOT at a
    # scratch tree sees no ratchet there.
    return ROOT / "tools" / "quality_ratchet.py"


def run_ratchet(failed):
    """The quality ratchet is one more check; its one summary line is its output."""
    env = dict(os.environ)
    env.setdefault("MSUF_LUA51", LUA)
    run = subprocess.run([sys.executable, str(ratchet_path()), "--check"], cwd=ROOT, capture_output=True, text=True,
                         errors="replace", env=env)
    lines = (run.stdout + run.stderr).strip().splitlines()
    if run.returncode == 0:
        print("ok   " + (lines[-1] if lines else "quality ratchet"))
        return
    failed.append("quality_ratchet.py --check")
    print("FAIL quality_ratchet.py --check")
    print("\n".join(lines))


def report_case(name, command, result, verbose):
    label = " ".join([name] + [Path(a).name for a in command[2:] if a != str(ROOT)])
    if result.returncode:
        print("FAIL " + label)
        print((result.stdout + result.stderr).strip())
    else:
        if verbose:
            print("ok   " + label)
        for line in (result.stdout + result.stderr).splitlines():
            message = line.strip().lower()
            if message.startswith(("skip:", "skip ", "skipped:", "skipped ")) or "check skipped" in message:
                print("SKIPPED:", label, line)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("filter", nargs="?", default="")
    parser.add_argument("--verbose", action="store_true", help="also print every successful case")
    parser.add_argument("--jobs", type=int, default=default_jobs(),
                        help="parallel worker count for independent contracts (default: up to 6; 1 for serial)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    wanted = args.filter
    if wanted.startswith("@"):
        import suite_dev
        return suite_dev.run_group(sys.modules[__name__], wanted[1:], args.verbose, workers=args.jobs)
    tests = sorted(p for p in (ROOT / "tools" / "tests").glob("suite_*")
                   if p.suffix in (".lua", ".py") and p.name not in HELPERS and wanted in p.name)
    ratchet = ratchet_path().is_file() and wanted in "quality_ratchet"
    failed = []
    total = 0
    items = [(test.name, command) for test in tests for command in commands(test)]
    for test_name, command, run in execute_batch(items, args.jobs):
        total += 1
        report_case(test_name, command, run, args.verbose)
        if run.returncode:
            failed.append(test_name)
    if ratchet:
        total += 1
        run_ratchet(failed)
    words = ROOT / "tools" / "search_words" / "build_search_words.py"
    if words.is_file() and wanted in "build_search_words.py --check":
        # The committed Menu/SearchWords.lua must be what tools/search_words builds.
        total += 1
        label = "build_search_words.py --check"
        run = subprocess.run([sys.executable, str(words), "--check"],
                             cwd=ROOT, capture_output=True, text=True, errors="replace")
        print(("ok   " if run.returncode == 0 else "FAIL ") + label)
        if run.returncode:
            failed.append(label)
            print((run.stdout + run.stderr).strip())
    if wanted in "suite_inventory_diff.py":
        total += 1
        label = "suite_inventory_diff.py"
        run = subprocess.run([sys.executable, str(ROOT / "tools" / label)], cwd=ROOT,
                             capture_output=True, text=True, errors="replace")
        if run.returncode:
            failed.append(label)
            print("FAIL " + label)
        # The inventory owns its single summary line and names every open loss.
        print((run.stdout + run.stderr).strip())
    if total == 0:
        print("No tests matched: " + wanted, file=sys.stderr)
        return 1
    print("\n%d passed, %d failed" % (total - len(failed), len(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    # Lua contracts emit UTF-8 even on Windows with a legacy console code page.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
