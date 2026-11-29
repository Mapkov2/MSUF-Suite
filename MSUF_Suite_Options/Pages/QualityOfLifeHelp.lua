local _, P = ...
local Tr = P.Tr
-- The help of each settings section of the Quality of Life page, by section key:
-- the "?" popup of a feature and the tooltip of its row show it (QualityOfLife.lua).
local HELP = {
    navigation_hud = "The map follows you in the open world and lets clicks pass through. "
        .. "Use the shortcut to open or close it. Move the map and compass in MSUF Edit Mode.",
    keystone_preparation = "Adds ready check and countdown buttons below the keystone window for the group leader or assistant. "
        .. "Left-click starts the normal countdown; right-click starts the short countdown. Click again to cancel. "
        .. "Closing the window cancels your countdown when Blizzard allows it. Start the keystone with Blizzard's Start button.",
    forever_world_map = "Show known travel stops and roads on the world map. Click a marker to place a waypoint.",
    forever_flight_points = "Show discovered and undiscovered flight points from both factions on zone and continent maps.",
    gathering_tooltips = "Red means your skill is too low. The other colors show how far you are above the requirement.",
    profession_hints = "Hover over a profession skill bar for recipes, gathering zones, and where to learn the next rank.",
    castbar_art = "Adds a thin castbar frame and a dark spell-name panel below it. The Blizzard setup enables this artwork. "
        .. "Disable it to keep the MSUF castbar appearance.",
    glimmer_objects = "Quest item sparkle enables the game's own golden particles on eligible quest objects, including during "
        .. "combat. Turning it off may require restarting the game. The other switches control an extra effect on one "
        .. "nearby object selected by the game, outside combat; range and instance hiding apply to that extra effect.",
    glimmer_appearance = "Color, size, style and pulse apply to the extra effect on the selected interact target. The game's native "
        .. "quest sparkle keeps its own appearance.",
    auto_uprank = "Updates newly learned ranks after combat with an empty cursor. Lower ranks and macros are preserved by default.",
    self_combat_text = "Shows incoming damage and healing for you or your vehicle. Blizzard's own combat text is hidden while enabled and restored when disabled. Move the display in MSUF Edit Mode. During heavy bursts the oldest of the visible messages is replaced. The game may keep amounts private, so messages are never combined or filtered by their value.",
    floating_combat_text = "Choose where each kind of text scrolls. Click an event to preview its movement.",
    floating_combat_text_hits = "Nameplate placement requires a visible enemy nameplate. Blizzard's hit event does not identify the attacker.",
    floating_combat_text_gains = "XP, reputation, honor, resources and combat state can be enabled separately.",
    character_extras = "A small summary sits beside the Character tab of your character sheet and leaves with it. It lists your gear with gem sockets and how many are filled, open ones in amber (click a line to open socketing), the total durability of your gear and, if you like, your PvP item level. Its buttons open the Great Vault and the current expansion page. It updates while the sheet is open, at most once per frame.",
    character_model = "Shows the total durability of your gear on the character model, moved by the two offsets, and crops the edges of the gear slot icons on your character sheet and in the Inspect window.",
    character_flyouts = "Equipment choices (the list that opens from a gear slot) show the item level on each item, so you can compare without hovering. The arrows beside the gear slots can be hidden; hold Alt over a slot to open its choices.",
    popup_attention = "The Suite look gives Blizzard's dialogs a dark panel, and the Suite font sets their text font and size; each works alone, and without them dialogs keep Blizzard's look and fonts. A minimum height makes short dialogs taller once Blizzard has sized them; 0 keeps Blizzard's height. A custom position moves the first dialog and the ones Blizzard stacks below it; place it and set the height in MSUF Edit Mode.",
    popup_revive = "When someone offers you a resurrection, its dialog gets a green frame, optionally with Blizzard's ready check sound, and its accept button can get a green frame of its own. Accepting stays your click.",
    popup_toasts = "Loot toasts write the item quality as a word in its color, such as Epic or Rare, next to Blizzard's colored item name; currency toasts stay as they are. Money toasts can get a thin gold frame.",
    tooltip_details = "Adds guild rank, the hovered unit's target, item levels, the unit's current mount and item or spell details to Blizzard's main tooltip, and can show player names without titles. Your own item level and the one of the unit open in the Inspect window need no request. Item levels of other hovered players are a separate choice that sends inspect requests: at most one per hover, never while the Inspect window or another inspect is busy. Mounts are read once when a unit tooltip opens, out of combat; a change appears on the next hover. Place the fixed corner in MSUF Edit Mode; the cursor offsets apply to the cursor anchor.",
    dungeon_casts = "Lists the casts of attackable enemy nameplates while you are in a five-player dungeon, oldest first; the game runs each bar and timer. The game keeps spell, target, marker and interrupt details hidden from addons, so casts are never sorted or filtered by them: fading or hiding uses the game's important-spell flag (a hidden cast keeps its place in the list), raid markers sit on the spell icon, and the ready mark, an edge stripe or the whole bar, shows on interruptible casts while your interrupt is off cooldown. Dimming checks four times a second whether your interrupt reaches each listed enemy; a cast it cannot check stays bright. The interrupt is found from your talents and pet unless you enter a spell ID. MSUF Edit Mode shows sample casts for placing the list.",
    target_distance = "Shows an approximate range to your current target from the game's range checks of spells you know; values include the target's hitbox, and dashes mean that no known spell can tell. Write the text with {range} and {unit}. The estimate can sit below the target frame, following it when the frame moves, or anywhere on screen; MSUF Edit Mode moves both placements.",
    action_tracker_visibility = "Choose where recent actions appear. Delves have their own switch; battlegrounds and arenas share one, and other scenarios follow Outside instances. Where the tracker is switched off, it does not listen to your casts.",
    cursor_gcd = "The global cooldown can leave the ring for a fixed circle of its own size and opacity, shown next to casts. Place it in MSUF Edit Mode; its button there works while this choice is on.",
    stats_numbers = "Numbers can be percentages, combat rating or both on two lines, and stat names short or full. Leech, avoidance and speed each have their own value color; the other stats follow the strip's style.",
    stats_fps = "A frame-rate readout can sit below the strip or on its own, placed in MSUF Edit Mode. The MSUF Suite FPS key binding shows or hides it for this session, in combat too; a new choice here replaces that session switch.",
    mythic_reset = "The keystone notice remains local. The optional group announcement forwards only Blizzard's confirmed reset message immediately after your own reset request, while you are group leader. Failed attempts and resets by other players are not announced.",
    dungeon_portals = "Choose which learned portals the minimap flyout and the DataText portal and travel menus list: all of them, those of the current Mythic+ season, which the game keeps up to date each season, or your own set. Learned dungeon portals use secure buttons. Group suggestions require a verified dungeon map or an exact destination match and consider every learned portal. Unknown destinations show no suggestion; buttons hide in combat.",
    action_tracker = "Shows your most recent successful spells. Icons only uses the direction set in Layout and can show restricted spells when the game provides an icon. Row height sets icon size. Use MSUF Edit Mode to move and anchor the tracker.",
    action_tracker_colors = "Choose a style above or change these colors to make a Custom look. Rows update immediately.",
    repair = "Repairs only when the cost is within your limit. Guild funds are used first when allowed.",
    junk = "Uses Blizzard's Sell All Junk action when a merchant opens, including its per-bag exclusions. Hold Shift while opening the merchant to skip selling. The optional chat line confirms the request, not completed sales.",
    automation = "Choose whether holding the key pauses automation or enables it for the dialogue. Quests with a money cost and rewards with several choices stay manual.",
    filters = "An empty allow-list includes every quest. Separate quest IDs with spaces or commas. Daily and weekly exclusions leave a quest manual if its frequency cannot be read. Existing profiles keep their previous behavior until you enable an exclusion.",
    merchant_level = "Shows item levels on merchant equipment when Blizzard has loaded its item data. Buyback items and items without an item level stay unchanged.",
    merchant_list = "Replaces the merchant's pages with one list; scroll it with the mouse wheel or the bar. Right-click buys, left-click picks an item up and Shift-click asks for a quantity; linking and previewing work as usual. Purchases paid with currencies or items, or costing at least 150 gold, ask for confirmation first. The buyback tab keeps Blizzard's layout. Drop or click an item from your bags onto the list to sell it; one you can still refund asks whether to refund it.",
    vault_spec = "Shows the current loot specialization when you open the Great Vault. Updates if you change loot specialization while the window is open.",
    tooltip_ids = "Hold the selected key or choose Always to see IDs. You can press the key while a tooltip is open; the IDs stay until the tooltip is built again. Spell icon IDs and Blizzard's account character currency data are optional, and that data joins an open tooltip when it arrives. No ID or quantity appears when the client keeps it private.",
    tooltip_visibility = "Hide Blizzard's main tooltip in combat, in instances, or for selected item, spell and unit tooltips. MSUF unit and group frame tooltips keep their own visibility settings; aura tooltips keep their Show Tooltip switches. Each choice works independently. A hidden tooltip turns fully transparent, so Blizzard keeps handling it as usual.",
    item_counts = "Shows the number you own, including your bank and Warband bank, when the item tooltip has a public item ID. Optionally separate storage locations. Empty counts are omitted.",
    socket_gems = "Lists carried gem types beside Blizzard's socket window. Inspect each gem with its normal bag tooltip and confirm compatibility in the native socket window before applying it.",
    copy_spell_id = "Hover a spell and type /msufcopyspell to select its public ID in a small edit box. Press Ctrl+C to copy it. You can also pass an ID to the command. No clipboard action runs automatically.",
    mplus_score = "Adds the current-season Mythic+ score to the main tooltip of another player when Blizzard provides a public score. Unknown or restricted scores stay hidden.",
    class_colors = "Colors player names on the main tooltip with Blizzard's class palette. Other unit names keep their normal colors.",
    macro_builder = "Open General > Macros to build and save macros. This switch updates managed consumable macros outside combat.",
    profile_links = "Native character context menus offer Raider.IO and Warcraft Logs links. Select one to open a copyable URL; press Ctrl+C in its edit box. No chat message text is read, and no browser opens automatically.",
    waypoint_command = "Type /way x y for the current map or /way mapID x y. /msufway always works. The short /way alias is used only when no other addon owns it.",
    daily_comfort = "Cinematic confirmation can be skipped after you choose to exit. Automatic skipping is a separate option and also skips movies. Both stay inactive during combat, and a vehicle sequence always keeps its exit confirmation. Hide tutorials while this helper is enabled, prefill the DELETE word while keeping the final confirmation manual, hide only the successful screenshot notice, or open your character window at merchants on the tab you used last. At the auction house, Blizzard's filter button is marked while Current Expansion Only is off; tick it there once and Blizzard keeps it for this character.",
    daily_cvars = "Optional Blizzard settings for the map, sound and low-health or alternate screen flashes. MSUF restores the previous value when you turn a choice or this helper off. Changes you make yourself in Blizzard settings while this helper runs are respected.",
    collection_markers = "Clear only new mount, pet and toy fanfares acquired while this helper is active. Your collection entries remain available. Each collection type can be switched off independently.",
    guild_privacy = "Type /msufguildprivacy or use the small ON/OFF button above the main chat window. Any chat window containing Guild or Officer is covered in full, including other channels in a mixed window. The guild chat in the Guild & Communities window can be covered as well; other communities stay visible. Reveal the chat again with the click chosen here. Messages keep arriving underneath.",
    ui_error_filter = "Hide only the selected error types. Blizzard keeps handling all other messages and their sounds. Each choice remembers and restores its previous display state when you turn it off.",
    cursor_effects = "A ring around the mouse pointer that makes it easy to find. Pick its shape, size, color, an optional short trail and a centre dot; No ring keeps only the dot or the progress fill. The camera mode shows ring, dot and trail only while you hold a mouse button down on the game world to turn the camera. The highlight follows the pointer only while something is shown, and it moves nothing while the pointer rests.",
    cursor_progress = "Blizzard's own cooldown swipe fills the ring: the global cooldown after each ability, and casts or channels while they run. A cast takes the place of the global cooldown until it ends; the bright edge marks how far the cast has come.",
    cursor_when = "Limit the whole highlight to combat, to instances or to the open world, then give the pointer ring, the global cooldown and the cast fill their own combat rule. Nothing follows the pointer while it is hidden.",
    expansion_shortcuts = "An adjacent button opens a small menu for expansion, Great Vault, Adventure Guide and world map pages. Blizzard's landing button keeps its own click behavior. Menu actions are disabled in combat.",
    secondary_stats = "Critical strike, haste, mastery and versatility as your character sheet shows them; leech, avoidance and speed can each join the strip (speed is the stat, not your running speed). Show only in combat hides the strip outside fights. Values the game hides show a dash, and the strip updates from your stat events. MSUF Edit Mode moves the strip.",
    pet_status = "Warn when your pet is missing or dead. By default, the missing warning applies to Hunters and Warlocks; the dead warning applies to any class with a pet. MSUF Edit Mode moves the alert.",
    movement_cue = "Enter up to eight spell IDs for movement abilities. When movement begins, the first known, ready and usable spell appears briefly; a shared 20-second cooldown limits notices. Empty IDs do no work. MSUF Edit Mode moves the cue.",
    burning_rush_cue = "For Warlocks: show Burning Rush only while its aura is active in combat. Blizzard's native aura container follows the aura; Suite does not scan auras. MSUF Edit Mode shows a sample and moves the cue.",
    group_death_alert = "Reports the first observed death of each group member during combat. Local chat, a screen notice and a sound can be selected separately. Simultaneous deaths share one sound. Optionally include your own death. The listener is active only while you are grouped and in combat.",
    release_protection = "Hold the selected key while clicking Release Spirit. The release button stays hidden until you hold it; resurrection and death recap remain available. Choose where to use the protection. Blizzard's automatic release timer is unchanged.",
    bloodlust_lockout = "Shows your own Bloodlust exhaustion while in a group, or a ready state if you prefer. Relevant player aura changes update it; MSUF Edit Mode moves it and previews the locked state.",
    group_finder_locations = "Shows the area of each listed player or group leader. "
        .. "Locations update with Blizzard's search results while the browser is open. Missing or restricted areas stay hidden.",
    group_finder_double_click = "Double-click a search result to open Blizzard's application dialog. With submit on double-click, the second click also signs up with the roles already chosen in that dialog; hold Shift to review it instead. A saved note can appear beside the dialog for copying; it is stored when you finish editing.",
    group_finder_applicant_sort = "Sort applicants for your own Mythic+ listing by their average member score, highest first. Ties keep Blizzard's order. If any score is missing or restricted, the native order remains. The closed list is untouched.",
    mythic_auto_queue = "Confirms Mythic+ role checks with saved roles. Invitation reminders have their own switch; accept invitations in Blizzard's dialog.",
    group_finder_exit = "When the native group listing panel closes with applications still active, show their count in your own chat. Your applications remain active and no group chat is sent.",
    trusted_invites = "Accept only ordinary party invitations from the relationship types you select. Invites remain manual in combat, while grouped, during queue-loss or quest-session confirmations, or when Blizzard asks you to choose a role. The native popup handles the final action.",
    raid_shortcuts = "Type /msufraid to expand Blizzard's Raid Manager, /msufpull [1-60] for its native countdown, or /msufmark tank or /msufmark healer to mark one unambiguous party member. Optional automatic markers work only for one clear tank or healer in a five-player party, as leader or assistant. Existing and occupied markers are respected. Countdowns, markers and ready checks wait while Blizzard restricts them during combat, encounters and keystones; automatic markers try again afterwards.",
    keystone_command = "Type /keys or /msufkeys to see your own current keystone. Add party, raid or instance to share it in that channel. /keys group requests keys from group members running this Suite helper. The /keys alias is used only when another addon has not claimed it. Inside dungeons and raids Blizzard locks chat for addons; your key is then shown only to you.",
    delve_sole_power = "Only in an active Delve and outside combat: if the player choice has exactly one enabled spell option, one button and no confirmation, MSUF selects it once. Other choices remain manual.",
    loadout_reminder = "Shows your current talent build and loot specialization on ready checks, when a dungeon queue pops, or when you enter an instance. It never changes your talents or loot spec.",
    loadout_expectation = "Save your current build and loot specialization for this character in the active profile. A different selection highlights the reminder. Clear the saved selection to show current information without a comparison.",
    quiet_popups = "Choose each Blizzard popup separately. The feature hides its window when it appears and leaves the underlying game events intact. Combat lockdown can prevent hiding a protected window.",
    collection = "Adds automatic collection on top of Blizzard's own Auto Loot setting, which stays unchanged. Locked slots and confirmations stay manual.",
    history = "Hides or briefly shows the loot history window. Need, Greed and Pass popups stay available.",
    loot_rolls = "Manual rolls with player counts and results. Identical drops have separate results. Gamepad uses Blizzard's window.",
    manual_rolls = "Start a local 30-second round in the window, or type /msufrolls followed by an item link in chat. "
        .. "The first standard roll per group member counts.",
    merchant_quest_needs = "The exclamation mark and number appear only when a collection objective matches the "
        .. "merchant item's name and the quest count matches the number you carry.",
    open_containers = "Only containers newly acquired after enabling this helper are opened. It waits for combat to end, opens one at a time, and leaves them to you while you hold Shift or a loot window or a window that gives item use another meaning is open: merchant, bank, guild bank, mail, trade, auction house, scrapper, socket, upgrade and similar. Warbound containers stay unopened unless you allow them; profiles that used this helper before keep opening them. Midnight Artisan payouts can wait while your Shard of Dundun is capped.",
    marked_sales = "Enter up to 200 item IDs. A button appears only at a merchant and previews eligible stacks; clicking it opens a confirmation. The helper checks item identity, quality, value, quest status and bag position again before requesting sales. Equippable items require a separate opt-in.",
    filtered_loot = "Shows up to three extra compact notices for Blizzard personal item-loot toasts. Filter by minimum quality, mount or pet items, and optionally up to 100 item IDs. Native Blizzard notices remain visible; ordinary bag additions without a toast are not included.",
    trainer_all = P.Suite.Client.isForever
        and "Shows the cost and shortfall for available paid abilities in the current trainer list. Learn through Blizzard's button."
        or "At a trainer, review the count and combined gold cost before buying. The button learns only abilities already available at confirmation, checks each step again, and stops when the trainer closes, combat starts or the list changes. Profession choices and rank steps stay manual.",
    upgrade_equipment = "Opens your character window, on the tab you used last, when an item upgrade merchant opens. It closes only a window this helper opened and waits for the end of combat to open or close it.",
    profession_outfits = "Selected profession outfits and cosmetic auras are removed outside combat. Fishing is excluded. Noggenfogger skeleton removal also removes its underwater-breathing effect. Client refusal stops this helper until settings change.",
    log_dungeons = "Choose the dungeon difficulties where MSUF starts the combat log. Mythic+ begins when the keystone starts.",
    log_raids = "Choose the raid difficulties where MSUF starts the combat log.",
    log_other = "Battlegrounds, arenas, scenarios and delves are independent choices.",
    log_exit = "MSUF stops only a log it started. A log that was already on stays on. Re-entering selected content cancels a pending stop. WoW writes the log in its Logs folder.",
    xp_bar = "Choose Clean Modern, Midnight Blue, neutral Midnight Dark glass or MSUF Forever's dark gold frame. All use MSUF's bar texture and font. Turn the 20 XP divisions on or off. The lower line can show session gain, XP per hour and time to level. Move or resize the bar in MSUF Edit Mode; its popup edits X, Y, width, height and scale. Hover for exact values. A session survives /reload and starts fresh on the next login.",
    innervate_cue = "Retail Druids only. Every incoming whisper in combat is a possible Innervate cue; message text cannot be inspected reliably during chat lockdown. The alert waits for a publicly known Innervate cooldown, or shows a generic cue when readiness is unavailable. A preferred target can be outlined on an MSUF group frame resolved outside combat. MSUF Edit Mode previews the alert and edits its position and size.",
    durability_warning = "Shows the lowest equipped durability below your chosen threshold, outside combat. MSUF Edit Mode shows a sample even when your gear is repaired. Its popup edits X, Y, width, height and scale.",
    loot_window = "Shows each loot slot as a row with its icon, name, quality or quest line and amount, at the mouse cursor or a "
        .. "fixed place. Click a row to loot it; Shift-click links the item, and the mouse wheel shows further slots. Blizzard's "
        .. "window keeps running unseen, so Escape, confirmations and closing behave as before. Gamepad mode, master loot and loot "
        .. "the game keeps from addons use Blizzard's window. Click or drag the parts of the preview to style them.",
    loot_feed = "Lists what reached your bags, with the amount you actually received, also with auto loot. Loot another player "
        .. "takes from a shared corpse does not appear. Place the feed in MSUF Edit Mode.",
    battle_res = "Shows Blizzard's shared battle resurrection charges in an active Mythic+ run or raid encounter. The icon counts down to the next charge using Blizzard's cooldown display. Hidden when the shared pool is unavailable. MSUF Edit Mode previews the display and edits X, Y, width, height and scale.",
    flight_hud = "Retail only. Shows while Skyriding is available, or only in flight if selected. Choose bars or Blizzard Vigor gems; gem scale and a refill sound are optional. Separate bar heights, Surge icon size and speed-value offsets are under Text and bars. MSUF Edit Mode previews the HUD. Unknown charge values display as dashes.",
    threat_meter = "WoW Forever only. Lists your group's threat on the watched enemy from Blizzard's threat data, highest first; for a friendly target, its enemy is used. Values the game keeps hidden are left out. Turn the mouse wheel over the window when more members are listed than rows fit. The red mark shows where you would take aggro, which is not the point where you match the tank. The meter repaints at most five times a second and reads no combat log.",
    flight_route = "Forever only. Route times are learned from completed flight-master journeys and kept in this profile. A first journey has no invented estimate. Early landing does not overwrite a full-route time. Intermediate stops come from the native taxi map; its tooltip can preview the route. Land at next stop requests the next available landing point.",
    flight_bar = "Shows the flight as one slim bar instead of the card: the destination on the left, the time left on the right "
        .. "and a bar the game fills until you arrive. MSUF Forever matches the Forever skin with graphite glass, a "
        .. "gold-trimmed frame and a gold fill; Modern is the slim dark bar without a frame. The bar follows the Suite "
        .. "look chosen under Skinning: MSUF Forever there draws MSUF Forever, any other look draws Modern in that "
        .. "look's accent color. A style chosen here sets its bar color and holds until the Suite look changes. "
        .. "A route without a known time counts up with an empty bar. Land at next stop is only on the card. "
        .. "While you fly, the bar can take the place and size of the MSUF experience bar; the experience bar returns "
        .. "when you land.",
    flight_typography = "Choose an MSUF or SharedMedia font and bar texture. Font size, outline, shadow, Smooth/Sharp/Slug rendering, bar height and spacing update the HUD immediately. Slug has no shadow.",
    flight_colors = "Pick a preset above or use the three color dots in this header for your own colors. Changing a color marks the look as Custom. Panel opacity and empty bar opacity are separate.",
    player_auras = "Restyles Blizzard's own buff and debuff buttons beside the minimap: icon size, icons per row, spacing, outline, text and where the block sits. Blizzard still owns the auras, their tooltips and right-click cancelling. Set the position and the debuff row offsets here, or drag each row in MSUF Edit Mode; Blizzard's Edit Mode does not place them. Each row's icon skin is chosen on the Icon Skins page.",
    player_aura_skins = "Gives Blizzard's player buffs and debuffs the icon skins you chose on the Icon Skins page, at Blizzard's own size and layout. The skins are painted once, out of combat, and no code runs on aura updates. While Player aura layout is on, it paints the buttons itself and this switch waits.",
    world_quest_tab = "Retail only. Lists the world quests of the area your world map shows, with their rewards. "
        .. "Filter by reward type or search quests and rewards, and select a quest to track it. "
        .. "The shortest remaining time comes first.",
    quest_reward_value = "Forever only. When a quest offers a choice of rewards, the one with the highest vendor value, counting its stack size, is marked. Nothing is selected or turned in for you.",
    auction_price_tooltip = "Show auction prices, vendor sell prices and what a replacement costs after selling the equipped item.",
    mail_recipients = "Remembers your characters that you visit while this helper is on and lists them beside the mail window. Click a name to fill the recipient, right-click to hide or restore it, and search by name. Only characters on your current or connected realms are listed. Sending stays manual.",
    group_finder_tools = "A small panel beside the Group Finder search results. Its Search filters button saves your difficulty, minimum leader rating, role and dungeon choices in Blizzard's advanced search filter for your next manual search. Use Blizzard's Search button to search. It works on dungeon searches at maximum level, outside combat, and signs you up for nothing.",
    group_finder_statistics = "Counts what happens to your Mythic+ applications: applied, invited, accepted, declined, cancelled and expired. Choose whether the numbers cover this session, this character or your whole account; the panel beside the search results shows them and can reset the chosen count.",
    fishing_comfort = "Forever only. A secure fishing key that casts Fishing, equipping the rod you choose first, and a second key that applies the lure you choose. Set both under Keybindings > MSUF Suite. Each action needs your key press; interacting with the bobber stays manual. The optional sound profile sets your fishing volumes while you cast and restores them afterwards.",
    auto_responses = "Each response is its own switch and none acts in combat. A summon that skips a starting area, and a resurrection during a boss encounter or while Blizzard makes you wait, stay yours. Party invite declines never touch friends, Battle.net friends or guild members, and invites that ask for a role or start a quest session stay yours. A chat line can report each response.",
    sound_volumes = "Sets music, ambience and effects volumes for the activity you are in. Volumes change out of combat only, and MSUF restores the ones it set when you turn this off, unless you changed them yourself meanwhile. Turn this off to keep your own volumes and only mute sound files below.",
    sound_world = "Volumes in the open world, outside dungeons, raids, battlegrounds and arenas.",
    sound_party = "Volumes in five-player dungeons, delves and scenarios.",
    sound_raid = "Volumes in raid instances, Raid Finder included.",
    sound_pvp = "Battlegrounds and arenas keep your own volumes until you switch this profile on.",
    sound_files = "Silences the game sound files whose IDs you list, such as a mount or summon sound; up to 200. MSUF mutes exactly the files listed here and plays them again when you remove an ID or turn this helper off, and it leaves files muted by other addons alone. Muting works whether or not volume profiles are applied.",
    saved_waypoints = "Save named map points and activate the next stop with a click. Saving never moves you or sets a pin; a point is pinned only when you choose it, and can be tracked in Blizzard's navigation.",
    navigation_basics = "Follow quests, map pins and saved places with a world marker, destination card and direction arrow.",
    navigation_appearance = "Scale the waypoint with its distance",
    navigation_sources = "Show the map pin and focused quest on the flight map",
    navigation_audio = "Sound on entering the destination area",
    navigation_integrations = "Let guide updates replace a manually selected destination",
    notice_history = "Keeps a short local history of the notices the Suite showed, combines repeats that arrive "
        .. "within the chosen time and opens the settings a notice came from.",
    bnet_toast = "Move Blizzard's Battle.net toast in MSUF Edit Mode and give it a Suite look and font. "
        .. "Nothing of it runs in combat unless the toast shows.",
    inventoryProtection = "Items you protect are skipped by every sale action of the Suite. With the equipment set switch on, all equippable items are protected while any equipment set exists, because exact set membership is not available to this helper. Manage the protected items in the inventory tool.",
    cheapestItem = "Click the bag button to review the ten cheapest stacks by vendor value. The window also opens when loot cannot fit in your bags. "
        .. "Click Delete next to a stack to make room. The window opened from your bags also offers to delete three stacks after confirmation. "
        .. "Right-click a stack to protect that item type. Only Poor items are offered by default, with a maximum of Uncommon. "
        .. "Quest items, refundable items, equipment set items, items protected by Never sell items and items without a vendor price are skipped. "
        .. "Stacks above Poor always require confirmation. The tool works outside combat.",
    mailTemplates = "Prepare mail to your own recorded characters with a saved subject and item quantities. Applying a template fills the mail form; sending stays manual.",
}

-- The translated help of a section; nil for a section without text.
function P.QoLHelpText(section)
    return Tr(HELP[section])
end
