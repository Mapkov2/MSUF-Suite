# Architecture and validation

The Suite loads after Midnight Simple Unit Frames. `MSUF_Suite` owns shared
configuration and the module catalog; feature addons and the skin engine load
their runtime through their own manifests. `MSUF_Suite_Options` also depends on
the host's load-on-demand Options addon. English text is the fallback, and a
selected locale is supplied by one locale companion addon.

## Core load rule

The core loads at every login, before any module. A file belongs in
`MSUF_Suite/` only when its code must exist before a module addon loads: the
platform and safety primitives, the settings schema and catalogs, profiles and
the factories new profiles start from, the host bridge, first-run setup, the
entry points (commands, public API, startup) and owners shared by several
addons or by a module runtime and its menu preview, which renders without the
runtime. Everything else lives in its feature addon.
`tools/suite_core_manifest.json` gives every core file a group and that
group's reason. `suite_core_manifest_contract.py` fails on an unclassified or
stale core file, on a growing `unreviewed` group (files that predate the rule
and still need a reason or a move) and on core data over 64 KB without a
named runtime reader.

## Ownership

- `Core/Platform.lua` owns public-value readers and the shared safety primitives.
  Restricted values must reach supported native setters without Lua comparisons.
- `Core/Suite.lua` owns module configuration and lifecycle. Catalog files define
  defaults, validation rules and menu metadata; feature runtimes consume those
  definitions instead of maintaining a second settings schema.
- `Core/Profiles.lua`, `ProfileIO.lua` and `ProfileVariants.lua` own profile
  mutation, transfer and overlays. A rejected mutation must preserve the active
  effective configuration, and history restore must update the runtime as well
  as the saved profile. Profile variants never hold profile data
  (`Build.ProfileData`: whole lists, layouts by specialization, bookkeeping);
  a cooldown manager variant fills single bars through `variantLists`, keyed
  by specialization so Retail and WoW Forever stay apart.
- `Core/ProfileClients.lua` keeps Retail's and WoW Forever's data apart in
  profile strings: a profile holds this client's cooldown manager and parks
  the other client's (`clientParked`, with what the client's MSUF profile
  variants set of it), strings name their client and carry
  the exporting character's action bars, and an import takes a client's part
  from the string, else from the profile, else the defaults. Action bars are
  written only after the player agreed (`Snapshots.lua` AskProfileSetup): one
  question for the key bindings of the string's exporter, offered on either
  client (the bars' key commands are the same in both games), and one for the
  spells, offered only on the client they were saved on and only to the same
  class and specialization. In MSUF's profile workbench they are one reviewed
  value of the Suite snapshot.
- `Core/HostBridge.lua` and `HostBridgeMenu.lua` provide the shared boundary for
  host settings and Menu2 services, including late Options loading. New callers
  belong here. Feature addons read MSUF globals only through the bridge's
  named getters (`Core/HostBridgeRuntime.lua`: font epoch, profile codec,
  edit mode API, target frame, bar textures), which read the same globals at
  call time. Existing compatibility reads in platform, font and nameplate
  helpers, and the shared runtime's edit mode, runtime and surface reads
  (many test fixtures load it with a stand-in Suite that has no bridge), still
  need case-by-case migration; moving them must preserve their
  optional-provider behavior and fallback. `suite_host_globals_contract.py`
  freezes those reads (`tools/suite_host_globals_baseline.json`) and keeps new
  ones out.
- `MSUF_Suite_Options/Menu` owns shared navigation, metadata and controls;
  `Pages` owns feature-specific layout. Search and resets use the same settings
  definitions and keep saved source and choice identities stable.

## Adventure Planner

`MSUF_Suite_AdventurePlanner` is an independent load-on-demand feature addon.
Core owns its `planningTools` catalog and saved module settings; the addon
requires only Core and the shared Modules runtime. It retains the existing
`RootDB.suitePlanning` and `CharacterData("planning")` storage. The retired
run summary's `CharacterData("runSummary")` records stay saved; only the
raid-record migration in `MSUF_Suite_HUD/RaidRecords.lua` still reads them.
Moving code never introduces another SavedVariables owner or resets records.
Shared loadout reading lives in `Modules/LoadoutSnapshot.lua`; optional group
finder operations are accessed through the active tool instance.

World lifecycle listeners remain armed during combat but perform no native
state reads there. Leaving the world cancels pending captures and updates only
last-seen time; gold and equipped item level come from live updates. This
avoids persisting temporary teardown zeroes while retaining a real zero balance.
Window and accordion animation groups stop on hide; resizing uses a transient
mouse-held driver. Reduced motion bypasses transitions.

## HUD

`MSUF_Suite_HUD` holds the modules of `Core/Catalog/HUD.lua`: the objective
tracker with its raid and Mythic+ views, announcements, quest progress and the
AFK screen. Like other feature addons it loads on demand
after the shared runtime, so a profile without HUD modules never compiles
them. `MSUF_Suite_Modules` keeps the code several addons share (surfaces,
timers, dialogs, edit mode, data sources and the like) plus the small modules
that run there by design (notice history, world quests, native cooldown
visibility). The quest objective label split (`Modules/QuestObjectiveLabel.lua`)
stays shared because Quality of Life's merchant quest needs read it. Neither
addon owns SavedVariables; HUD records stay in the core's character data.
Tests that load runtime or HUD files by name resolve them with
`tools/tests/runtime_files.lua`.

## Folder layout

Quality of Life groups its files by domain and the options pages by feature,
following the name prefixes the files already carried:
`MSUF_Suite_QualityOfLife/Navigation/`, `.../Group/`, `.../Loot/` and so on,
and `MSUF_Suite_Options/Pages/Nameplates/`, `.../Pages/Chat/` and so on. Files
without a shared prefix stay in the folder root. The TOCs list the paths;
tests that load a file by name resolve it with `tools/tests/addon_file.lua`.
The core keeps its flat `Core/` folder because other checkouts and the host
API notes name its files directly.

## Setup presets

The optional installer layouts (Modern Dark, MSUF Blizzard, Dark Raid,
Pre-Midnight and Wayfarer) are encoded frame, module and skin profiles in the
load-on-demand `MSUF_Suite_Presets` addon. Only setup reads them, so they no
longer load with the core at every login. `Core/Presets.lua` owns the access:
`Presets.Layout(layout, part)` and `Presets.Get(name)` load the addon on first
use, and its `Register.lua` hands the strings over. A missing or disabled
addon leaves those layouts unavailable; it never falls back to other frames.
The standard Suite and Forever factories stay in the core because every new
profile starts from them, and so do Dark Raid's dungeon lists
(`Core/DarkRaidDungeonLists.lua`), which profile variants read at runtime.

The presets are generated data. `tools/build_*_factory.py` write them into
`MSUF_Suite_Presets/`; a new, changed or temporary preset only needs its file
there, a line in that TOC and its id in the `LAYOUTS` table of
`Core/Presets.lua`. `suite_presets_lod_contract.lua` pins the load boundary.

## Embedded skin

`MSUF_Suite_Skin/Core` owns the database, theme, safety, registry and public API.
`Rendering` owns reusable surfaces, geometry, controls and motion. `Adapters`
connect those operations to individual Blizzard surfaces. The TOC specifies
their dependency order; an adapter must not introduce another owner for a shared
window, font, history transaction or animation.

Native hooks persist after module disable. Their callbacks must respect current
ownership and enabled state; finite continuations and animations must release or
cancel their pending work. Protected geometry and deferred work follow the
combat gate. Event-derived combat state covers the transition before native
lockdown becomes true. A hidden or inactive surface should not repeatedly scan,
create controls, or retain a refresh driver without a pending obligation.

The embedded engine retains its legacy public API for integrations. Host access
still goes through the Suite bridge. A compatibility adapter must preserve old
host behavior while keeping the normal current-host route explicit.

## Offline validation

Run `python tools/run_suite_tests.py` with Python 3.12+ and Lua 5.1. Set
`MSUF_LUA51` to the Lua executable when using another machine. A filter is an
optional positional argument; an empty selection is a failure. Filters execute
only their selected contracts, so a filtered success is not a full Suite pass.

The integration contracts currently require these sibling source fixtures:

| Fixture | Purpose |
| --- | --- |
| `MidnightSimpleUnitFrames-8.0` | Active development host for Retail and Forever |
| `MidnightSimpleUnitFrames-7.0` | 7.x release fixture for existing compatibility checks |
| `_repo_backups/6.22` | Frozen legacy host compatibility |
| `MapkoSkin` | Legacy skin migration and compatibility |

Record exact host revisions and any working-tree differences with a result.
Those fixtures are test dependencies and are not included in a Suite release.
The current runner depends on this local layout; the repository does not yet
provide a self-contained CI job for the complete host matrix.

### Core 8 development checks

Run these commands from the Suite checkout with the Core 8 sibling above.

```powershell
python tools/suite_dev.py list
python tools/suite_dev.py inspect chat
python tools/suite_dev.py inspect setting chat.hideCombatLogTab
python tools/suite_dev.py --client forever dependencies chat
python tools/suite_dev.py quality
python tools/suite_dev.py test changed --plan
python tools/suite_dev.py test chat
python tools/suite_dev.py verify integration
```

The inspector runs the client catalog and reads the Mainline manifests. It lists
direct HostBridge references, required and optional addons, followers and matching
tests. Literal references are hints. Dynamic keys and aliased methods can be
absent. Use `--json` before an inspection, quality, routes or test plan command.

`quality` reports required dependency and follower cycles, missing links,
repeated catalog keys, missing catalog pages, shared changes and functions with
over ten parameters. Use `quality --all` to scan signatures outside the diff.
Review these warnings alongside the existing quality ratchet and inventory.
Warnings alone do not reject a change. Failed scans return a nonzero exit code.

`test changed` includes staged, unstaged, deleted and untracked files against
HEAD in both checkouts. It uses catalog owners, page and test names and follows
links to suggest coverage, and always adds integration for relevant changes.
A Core change or an unmapped shared file requires wider validation. The plan
lists excluded historical fixtures. An empty selection fails. Keep full release
checks for every change that requires them.

Integration boots Core alone on Mainline and Forever, then checks the Suite's
host API, profile changes, editor placement, live search updates, coverage and
saved navigation. Each case runs in a separate process. These are offline tests.
To run the developer tools' own tests use `python tools/suite_dev.py test tooling`.

Before moving controls, save a new snapshot **outside the checkout**. Compare
again after editing. Use a fresh filename for each baseline.

```powershell
python tools/suite_dev.py routes --save "$env:TEMP/suite-before.json"
python tools/suite_dev.py routes --compare "$env:TEMP/suite-before.json"
```

The comparison lists removed and added enUS search destinations for both
clients and Chat home, section and row placements. It preserves duplicates.
A move appears as a removal and an addition. Check intentional changes with a
saved target and confirm visual layout separately. The comparison is advisory.

### Release checks

The full runner includes contract tests, the quality ratchet and feature
inventory. Preserve frozen performance limits and compare native calls as well
as Lua instructions and allocation. A behavior correction needs a failing
original case and a successful corrected case. The package builder separately
checks selected addon dependencies, manifests and load references.

## Live acceptance

Offline tests model client behavior. Before release, exercise the changed areas
in Retail and Forever, including combat entry/exit, reload, profile changes,
protected UI actions, visibility and ownership release. Inspect Lua errors and
taint logs. Compare representative runtime CPU and allocation measurements on
the exact same build and scenario before asserting a performance improvement.
An installed or compiled package alone does not establish those results.
