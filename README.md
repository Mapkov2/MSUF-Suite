# MSUF Suite

**MSUF Suite is in beta for WoW Retail and WoW Forever.** It extends [Midnight Simple Unit Frames (MSUF)](https://www.curseforge.com/wow/addons/midnightsimpleunitframes) with tools for the rest of your interface. Start with a preset or turn on just the modules you want. You can move cooldowns next to your action bars, restyle your nameplates and leave your chat and bags as they are.

[msuf.dev](https://msuf.dev) | [CurseForge](https://www.curseforge.com/wow/addons/msuf-suite) | [Wago](https://addons.wago.io/addons/msuf-suite) | [GitHub releases](https://github.com/Mapkov2/MSUF-Suite/releases) | [Changelog](CHANGELOG.md)

## Getting started

1. Install **MSUF Suite** through CurseForge or Wago. Select the **Beta** channel if needed.
2. **MSUF 7.0 or later is required.** CurseForge installs it automatically. If you use Wago or install manually, install MSUF separately. Keep all bundled addon folders together when installing or updating.
3. Type `/msuf` in game to choose a preset, enable modules and preview your layout. Search for settings and save different layouts in profiles.

Native castbar artwork requires an MSUF build with artwork support.

**MSUF Suite - Locales** contains all translations and follows the menu language selected in MSUF. Disable this optional addon for English Suite text, then reload the interface. When updating from individual language addons, remove the old `MSUF_Suite_Locale_<locale>` folders.

## Modules

- **Action Bars** - Layout and appearance settings for your action bars.
- **Cooldown Manager** - Cooldown, buff, and buff bar displays. A cooldown can track a replacement buff selected by name or spell ID without changing the original cooldown.
- **Buff Reminders** - Reminders for missing buffs and consumables, including rank-aware Shaman shields and weapon imbues on Forever.
- **Bags & Bank** - Organize your inventory and customize bank views on Retail.
- **Character Panel** - Swap gear and choose currencies to track in your bags.
- **HUD and Tooltips** - Customize on-screen elements and the information shown when you hover over a unit.
- **Chat** - Chat styling, history, fading, and unread tab indicators. An interactive preview lets you select, move and position the window, text, tabs, input bar, copy button and sidebar icons, with matching settings, undo/redo and resets.
- **Minimap** - Minimap layouts, appearance, and shortcuts.
- **DataTexts** - Configurable information bars.
- **Damage Meter** - Damage Meter windows, display options, and previews.
- **Nameplates** - Styling for Blizzard's native nameplates.
- **Adventure Planner** - A separate load-on-demand addon for character progress, lockouts, keystones, preparation and personal notes. Enable it and type `/plan` to open it.
- **Quality of Life** - Group and dungeon tools, encounter information, death alerts, incoming combat text, and reminders.
- **Skinning** - Style Blizzard windows and supported addons. Choose square, rounded or slanted shapes and adjust colors, animations and smooth scrolling.

Some features depend on your WoW client. For example, Retail players can track Mythic+ keystones in the Adventure Planner.

On Forever, **Quality of Life > Map & Travel > Glimmer** is enabled by default and highlights the native interact target for herbs, ore and quest objects. Its mini preview shows the selected effect directly above the controls, even while the module is disabled. Choose its categories, range, color and effect; it pauses in combat and restores the interaction settings it owns when disabled.

## Profiles and presets

Modules can be enabled individually. The Suite includes shared profiles, setup presets, and previews in the MSUF options menu.
Built-in presets ship their custom textures in the Suite or use media supplied by the required MSUF addon.
If you add a texture from another addon to a profile, install that addon at the same path on the receiving client.

<details>
<summary>MSUF Blizzard</summary>

The optional **MSUF Blizzard** setup preset adds compact gold portraits, smooth shaded health fills, rounded inset borders and dark name strips with shadowed white text. Blizzard's native buff and debuff rows sit beside the minimap; target aura rows clear the name and portrait. Party and raid cards use Blizzard's native raid health texture, separate name headers and native role icons. Player buffs and HoTs sit inside the upper part of each card. Debuffs and external defensive buffs occupy separate lower corners. Raid layouts use columns of five, with room for 40 players or 20 in Mythic raids. Boss frames have a red name and level header, health and blue power bars, an overlapping gold portrait and a wider castbar underneath. Compact castbars use a yellow patterned fill and a full-width dark spell-name panel below them. Uninterruptible casts are grey.

The layout includes centered cooldowns, native styled nameplates, a round minimap with Blizzard's compass frame, a bottom action bar with gryphons, chat on the left and smoothly shaded overall damage meters on the right. Chat uses heavier Expressway text and a clock in the header, with Blizzard's message timestamps and unused side buttons hidden while the preset is active. The native queue-status eye sits on the minimap's upper-left edge at a compact size. Its bottom information bar separates Home and World latency with icons, followed by FPS, location and durability. It keeps Blizzard's original quest tracker and uses its authored gold colors. Global color palettes are available on the other setup presets. When the Skinning addon is enabled in the AddOn list, setup loads it and activates modern dark window skins with warm gold accents. Its two example screenshots are marked as layout references. Switch to Layout to preview your selected settings. Rerunning setup creates a separate profile and preserves your previous profiles.

</details>

<details>
<summary>Dark Raid</summary>

Dark Raid recreates Kuro's reference layout with compact dark unit frames, class-colored names, a vertical four-member party list, five-across raid grids, square center cooldowns, two-row action bars, native nameplate styling and side-by-side damage/healing meters. Player health includes one percentage decimal. Combat and healing potions, Healthstone and the learned racial sit below the frame as real cooldowns with inventory counts. A separate Darkness/Blur cooldown row with charge counts anchors above its right edge when those spells are known. The combat timer uses two-digit minutes and retains its last duration on compatible MSUF hosts. Boss buffs and debuffs sit outside their frames, with compact castbars below. Health fills are translucent while text stays bright. Missing health is neutral gray; the full-height flat blue area is the absorb shield, including at full health. Target auras sit above the frame. Its thin castbar sits directly below health. The reference pull and encounter timers above the target belong to the boss mod. Havoc has eight essential cooldowns and five raid utilities, following learned spells and their replacements. The bundled host profile variant uses seven utilities in dungeons. Six selected player auras share a centered lower row; Thrill of the Fight and the target Reaver's Mark occupy the upper row. With only one unit represented, that mixed row retains its native half-row anchor. A separate native Rending Strike container covers the Mark cell while that player buff is active, matching the observed glaive sequence. A lone upper icon still retains its half-row position. Full priority behavior outside the observed sequence, custom aura artwork and exact video colors remain unverified. A compact shared battle-resurrection count and recharge timer sit inside the player frame. The 24px player castbar sits between the lower aura row and the resource bar, with elapsed / total time and a separate lavender fill. The small left-side focus frame shows only its name, with a top-right raid marker and its own castbar directly below. The separate central duplicate enemy-cast display in the reference is not included. Interruptible casts are blue and uninterruptible casts red, including the native nameplate fill. Meters show totals and per-second rates with compact K/M numbers, integer values below 1000, and controls only on hover. The bundled host profile variant changes the second meter from current healing to Overall Damage Done in dungeons, and restores it on leaving. The native bag bar stays hidden without adding DataText strips. Standard bag key bindings remain available. Choose Dark Raid in the Suite setup. The installer includes a reference screenshot and preserves existing profiles.

</details>

## Beta feedback

Features and layouts may change during beta. Report bugs in the [Suite issue tracker](https://github.com/Mapkov2/MSUF-Suite/issues). Include your WoW client and build, the versions of MSUF and MSUF Suite, steps to reproduce the issue and any Lua errors. Screenshots help with layout problems.

## Development

See the [Skinning API integration guide](docs/addon-skin-api.md) for details on styling addon windows with `MSUF_Suite_Skin`.
Addons register their own windows and controls with `RegisterAddon(addonName)`.

Submit a plain FontString with `scope:SkinLabel(label)` to follow Suite typography and its
language fallback. Use `scope:Refresh(label)` after replacing the label's text
and `scope:Release(label)` to restore it. The existing `SkinFrame`, `SkinButton`
and `RegisterMenu` methods use the same scope.

See [architecture and validation](docs/ARCHITECTURE.md) for source ownership,
required host fixtures and the boundary between offline checks and live testing.
The addon version is declared in `MSUF_Suite/MSUF_Suite_Mainline.toc`.

## Copyright

Copyright (c) 2026 Mapko. All rights reserved. See [LICENSE.txt](LICENSE.txt). Bundled third-party components retain their own terms. See the notices for [Skinning](MSUF_Suite_Skin/THIRD_PARTY_NOTICES.txt) and [Quality of Life](MSUF_Suite_QualityOfLife/THIRD_PARTY_NOTICES.txt).
