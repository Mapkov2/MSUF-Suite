"""Run every Suite contract test with its required arguments.

Usage: python tools/run_suite_tests.py [name-filter | @integration | @changed | @tooling | @<module>]
Exit code 0 only when every selected test passes. After the contracts it runs the
quality ratchet (tools/quality_ratchet.py --check) and prints its one summary line;
a filter selects it with "ratchet". The search words check (tools/search_words/build_search_words.py
--check) runs the same way ("search_words").
"""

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
EXTRA = {
    "suite_cdm_homes_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_menu_setting_rules_contract.lua": [[flavor, str(MSUF_80)] for flavor in FLAVORS],
    "suite_qol_additions_contract.lua": [[], ["Forever"]],
    "suite_tooltip_enchant_contract.lua": [[], ["Forever"]],
    "suite_tooltip_health_text_menu_contract.lua": [[], ["Forever"]],
    "suite_anchor_popup_choices_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    # The 3x3 anchor grid on MSUF 7.0's real Menu2.
    "suite_anchor_grid_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    # The generic look page (LOOKS-SEAM.md) on the real Menu2 of MSUF 7.0 (Suite column fallback) and 8.0 (core columns).
    "suite_look_page_contract.lua": [[flavor, str(host)] for host in (MSUF_70, MSUF_80) for flavor in FLAVORS],
    # STYLE > Shapes on MSUF 7.0 (no frame shapes) and 8.0 (MSUF's frames row).
    "suite_shapes_page_contract.lua": [["Mainline", str(host)] for host in (MSUF_70, MSUF_80)],
    # The All nameplates tab; the six Layout orders need 8.0's core columns.
    "suite_nameplates_looks_page_contract.lua": [[flavor, str(host)] for host in (MSUF_70, MSUF_80) for flavor in FLAVORS],
    "suite_nameplates_friendly_visibility_contract.lua": [[], ["Forever"]],
    "suite_catalog_range_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_nameplates_friendly_rollback_contract.lua": [[], ["Forever"]],
    "suite_nameplate_extras_contract.lua": [[], ["Forever"]],
    "suite_enemy_cast_stack_contract.lua": [[], ["12.2"]],
    "suite_dev_bar_animation_contract.lua": [[str(MSUF_70 / "tools/tests/classpower_secrets.lua")]],
    # The monitor engine lives in MSUF 7.0's Options addon.
    "suite_dev_stutter_contract.lua": [[str(MSUF_70)]],
    "suite_trainer_learn_all_contract.lua": [[str(MSUF_70 / "tools/tests/classpower_secrets.lua")]],
    "suite_bags_audit_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_bank_item_level_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_native_search_overlay_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_editor_style_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_player_gear_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_category_scroll_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_combat_style_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_live_ui_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_workflow_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_list_query_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_physical_sort_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_merchant_buyback_search_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_merchant_availability_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_tab_selection_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_qol_cheapest_item_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_resize_transition_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_window_sizing_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_native_templates_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_partial_init_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_button_style_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_native_font_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_native_cvar_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_count_font_contract.lua": [[str(mode), font] for mode in (1, 2, 3) for font in ("inherit", "Explicit")],
    "suite_bags_replacement_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_panel_companion_contract.lua": [[], ["Forever"]],
    "suite_bags_panel_contract.lua": [[], ["Forever"]],
    "suite_bags_menu_preview_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_preview_samples_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_inspector_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_bags_preview_geometry_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_bags_reagent_merge_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_slot_border_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_caption_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_looks_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)]
        + [[flavor, str(MSUF_80), "bank"] for flavor in FLAVORS],
    "suite_bags_look_pictures_contract.lua": [[flavor] for flavor in FLAVORS],
    # The shared preview toolbar (Menu/PreviewToolbar.lua) on MSUF 7.0's real Menu2 widgets.
    "suite_preview_toolbar_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    # The Suite pages' menu motion through each host's own Menu2 helpers (8.0 is the reference).
    "suite_menu_motion_contract.lua": [["Mainline", str(host)] for host in (MSUF_70, MSUF_80)],
    "suite_chat_mover_popup_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_mover_popup_summary_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_chat_screen_coordinates_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_cdm_group_buffs_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_shared_place_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_self_target_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_native_data_refresh_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_usability_runtime_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_empty_preview_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_count_font_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_glimmer_default_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_replacement_aura_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_menu_geometry_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_buff_reminders_layout_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_buff_reminders_homes_contract.lua": [[]],
    "suite_buff_reminders_page_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_zoom_tab_geometry_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_nameplates_basics_view_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_nameplates_registry_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_nameplates_inspector_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_nameplates_homes_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_nameplates_preview_truth_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_nameplates_plate_size_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_nameplates_shell_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_nameplates_search_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_nameplate_bars_hook_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    # The shared editor shell (Menu/EditorShell.lua), once per module page that uses it; a module
    # whose page is not ported yet runs on the contract's fixture registry (the generic page).
    "suite_editor_shell_contract.lua": [[flavor, str(host), module] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)
                                        for module in EDITOR_MODULES + HUD_EDITOR_MODULES[flavor]],
    "suite_hud_registry_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_hud_basics_view_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_hud_homes_host_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_damage_meter_inspector_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_damage_meter_looks_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_skin_registry_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_tooltips_basics_view_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_navigation_hud_options_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_tooltips_registry_contract.lua": [[flavor] for flavor in FLAVORS],
    # The Tooltips page's look tab (Pages/Appearance/TooltipsLooks.lua on Menu/LookPage.lua).
    "suite_tooltips_looks_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_minimap_basics_view_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_minimap_registry_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_minimap_looks_contract.lua": [[flavor, str(host)] for host in (MSUF_70, MSUF_80) for flavor in FLAVORS],
    "suite_nameplates_lazy_tabs_contract.lua": [
        [flavor, str(MSUF_70)] + (["fallback"] if fallback else [])
        for flavor in FLAVORS for fallback in (False, True)],
    # The Chat page's Looks tab (Pages/Chat/ChatLooks.lua on Menu/LookPage.lua).
    "suite_chat_looks_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    # P.Set steps read "<page>, <setting>: <value>" where the host builds step labels (8.0), the setting name on 7.0.
    "suite_history_step_label_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_undo_part_switch_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    # A write's edited marks are part of its undo step: Undo takes them back, Redo brings them again.
    "suite_history_edited_marker_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_chat_preview_native_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_preview_visibility_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_snapshot_parity_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_sidebar_parity_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_positions_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_geometry_recovery_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_preview_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_chat_preview_geometry_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_damage_meter_recap_visuals_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_damage_meter_remote_spec_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_cdm_cold_catalog_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_planner_lod_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_planner_motion_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_gameplay_extension_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_qol_navigation_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_qol_ux12_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_loot_roll_menu_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_qol_accordions_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_xp_editor_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_player_aura_menu_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_history_owner_core_contract.lua": [[str(MSUF_70), flavor, mode]
        for flavor in FLAVORS for mode in ("contract", "overlay-contract")],
    "suite_planner_overview_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_planner_board_contract.lua": [[locale, "-", flavor] for flavor in FLAVORS for locale in ("enUS", "deDE")],
    "suite_menu_ownership_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_auto_responses_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_menu_lifecycle_budget_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_menu_closed_state_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_nameplates_login_index_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_options_load_budget_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_minimap_sections_contract.lua": [[], ["Forever"]],
    "suite_skin_micro_bar_frame_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_collapse_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_collapse_budget_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_motion_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_menu_coverage_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_addon_skins_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_addon_close_pipeline_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_close_style_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_barbershop_skin_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_menu_discovery_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_menu_transitions_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_combat_cold_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_combat_edge_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_window_action_combat_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_game_menu_combat_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_flight_map_chrome_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_quest_offer_footer_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_cooperative_controls_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_scroll_motion_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_surface_ensure_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_skin_rounded_windows_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_nameplates_aura_colors_contract.lua": [[], ["secret"]],
    "suite_forever_character_contract.lua": [[], ["secret"]],
    "suite_character_combat_skin_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_hud_contract.lua": [[], ["Forever"]],
    "suite_announcement_biome_contract.lua": [[], ["Forever"]],
    "suite_tracker_sources_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_options_menu_contract.lua": [[], ["Forever"]],
    "suite_options_menu_preview_fit_contract.lua": [[], ["Forever"]],
    "suite_navigation_contract.lua": [[host, flavor] for host in ("-", str(MSUF_70)) for flavor in FLAVORS],
    "suite_menu_ux_contract.lua": [[], ["Forever"]],
    "suite_buff_reminders_preview_contract.lua": [[], ["Forever"]],
    "suite_meter_menu_preview_contract.lua": [[], ["Forever"]],
    "suite_meter_native_preview_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_damage_meter_styling_contract.lua": [[], ["Forever"]],
    "suite_damage_meter_audit_contract.lua": [[], ["Forever"]],
    "suite_damage_meter_work_budget_contract.lua": [[], ["recap"], ["hidden"], ["faded"], ["picker"], ["title"]],
    "suite_damage_meter_preview_geometry_contract.lua": [[], ["Forever"]],
    "suite_meter_icon_layout_contract.lua": [[], ["Forever"]],
    "suite_preview_quality_contract.lua": [[], ["Forever"]],
    "suite_preview_interaction_contract.lua": [[], ["Forever"]],
    "suite_options_pages_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_quest_progress_menu_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_afk_layouts_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_search_provider_contract.lua": [[], ["Forever"], ["Mainline", str(MSUF_LEGACY)]],
    # Every reachable Suite setting has a menu search result (8.0 host, both clients).
    "suite_search_complete_contract.lua": [[flavor, "enUS", str(MSUF_80)] for flavor in FLAVORS],
    # Suite search results stay current while the menu is open and cost nothing in combat (8.0 host).
    "suite_search_alive_contract.lua": [[flavor, str(MSUF_80)] for flavor in FLAVORS],
    # Every kick-glow lifecycle/strict case runs in the routine gate.
    "suite_cdm_kick_glow_contract.lua": [[str(MSUF_70), mode]
                                         for mode in ("normal", "cold", "stale", "effects", "provider")],
    # The pandemic window search in German (default) and English.
    "suite_cdm_pandemic_search_contract.lua": [[], ["Mainline", "enUS"]],
    "suite_search_findability_contract.lua": [
        [flavor, locale, str(host), *mode] for flavor in FLAVORS
        for locale in ("enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW")
        for host, mode in ((MSUF_70, ()), (MSUF_80, ("conversation",)))
    ],
    "suite_skin_absorption_contract.lua": [[str(BRANCH / "MapkoSkin"), str(MSUF_LEGACY)],
                                           [str(BRANCH / "MapkoSkin"), "Forever"]],
    "suite_skin_msuf_bridge_contract.lua": [[str(MSUF_LEGACY), str(MSUF_70)]],
    # MSUF's real profile store renames with the Suite and skin stores.
    "suite_profile_rename_contract.lua": [[str(host)] for host in (MSUF_80, MSUF_70)],
    # MSUF's real profile workbench reviews and commits Suite profile strings.
    "suite_profile_workbench_host_contract.lua": [[str(host)] for host in (MSUF_80, MSUF_70)],
    # Profile variants through MSUF's real Retail and WoW Forever worlds.
    "suite_profile_variants_host_contract.lua": [[str(host)] for host in (MSUF_80, MSUF_70)],
    # Host API v2: the current multi-client Menu2 protocol and Suite link files.
    "suite_host_api_v2_contract.lua": [[str(host)] for host in (MSUF_80, MSUF_70)],
    "suite_load_graph_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_bags_native_bar_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_datatexts_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_datatexts_homes_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_datatexts_gallery_contract.lua": [[flavor, str(host)] for flavor in FLAVORS for host in (MSUF_70, MSUF_80)],
    "suite_datatexts_preview_geometry_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_datatexts_inspector_contract.lua": [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    "suite_datatexts_security_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_datatexts_load_conditions_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_actionbars_contract.lua": [[], ["native"], ["forever"]],
    "suite_actionbar_preview_geometry_contract.lua": [[flavor] for flavor in FLAVORS],
    # The Looks tab and the arrangement tiles on the real Menu2 of MSUF 7.0 and 8.0.
    "suite_actionbars_looks_contract.lua": [[flavor, str(host)] for host in (MSUF_70, MSUF_80) for flavor in FLAVORS],
    "suite_actionbar_snapshots_contract.lua": [["Mainline"], ["Forever"]],
    # Icon skins: a recording host, then MSUF 7.0's real skin engine.
    "suite_icon_skins_contract.lua": [[], [str(MSUF_70)], [str(MSUF_80), "rounded"]],
    "suite_gloss_material_contract.lua": [[], [str(MSUF_70)]],
    "suite_meter_gloss_contract.lua": [[flavor] for flavor in FLAVORS],
    "suite_minimap_icon_skin_contract.lua": [[], [str(MSUF_70)], [str(MSUF_80), "shaped"]],
    "suite_buff_reminder_skins_contract.lua": [["-", flavor] for flavor in FLAVORS]
        + [[str(MSUF_70), flavor] for flavor in FLAVORS],
    "suite_meter_icon_skin_contract.lua": [[flavor] for flavor in FLAVORS]
        + [[flavor, str(MSUF_70)] for flavor in FLAVORS],
    # The locale contract reads the live extraction through the same Python.
    "suite_locale_contract.lua": [[sys.executable]],
}


def commands(test):
    if test.suffix == ".py":
        return [[sys.executable, str(test), str(ROOT)]]
    if test.name == "suite_skin_msuf_bridge_contract.lua":
        return [[LUA, str(test)] + EXTRA[test.name][0]]
    return [[LUA, str(test), str(ROOT)] + extra for extra in EXTRA.get(test.name, [[]])]


# Each variant uses a separate Lua process and constructs its own in-memory editor world.
READ_ONLY_EDITOR_VARIANTS = {
    "suite_editor_shell_contract.lua", "suite_menu_geometry_contract.lua", "suite_menu_ux_contract.lua",
    "suite_nameplates_lazy_tabs_contract.lua", "suite_nameplates_preview_layout_contract.lua",
    "suite_nameplates_search_contract.lua", "suite_options_menu_contract.lua", "suite_search_findability_contract.lua",
}

def run_commands(test):
    batch = commands(test)

    def run(command):
        env = os.environ.copy()
        env["PYTHONIOENCODING"] = "utf-8"
        return subprocess.run(command, cwd=ROOT, capture_output=True, encoding="utf-8", errors="replace", env=env)

    if test.name in READ_ONLY_EDITOR_VARIANTS and len(batch) > 1:
        with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
            yield from zip(batch, pool.map(run, batch))
    else:
        for command in batch:
            yield command, run(command)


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


def main():
    wanted = sys.argv[1] if len(sys.argv) > 1 else ""
    if wanted.startswith("@"):
        import suite_dev
        return suite_dev.run_group(sys.modules[__name__], wanted[1:])
    tests = sorted(p for p in (ROOT / "tools" / "tests").glob("suite_*")
                   if p.suffix in (".lua", ".py") and p.name not in HELPERS and wanted in p.name)
    ratchet = ratchet_path().is_file() and wanted in "quality_ratchet"
    failed = []
    total = sum(len(commands(test)) for test in tests)
    for test in tests:
        for command, run in run_commands(test):
            label = " ".join([test.name] + [Path(a).name for a in command[2:] if a != str(ROOT)])
            if run.returncode == 0:
                print("ok   " + label)
            else:
                failed.append(label)
                print("FAIL " + label)
                # Preserve all findings in the caller's log. The local wrapper prints a short summary.
                print((run.stdout + run.stderr).strip())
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
