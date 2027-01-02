local _, P = ...
-- The module's runtime state (TOC order: Data, State, then its users).
local R = P.BuffReminders
-- Every runtime field of the module, one table per concern. The module
-- runtime sets config, context, active and id itself; nothing else is kept
-- on the module table. A field is nil until its file first sets it.
R.STATE = {
    -- Event registration (Controller). suspended: in combat every listener
    -- but PLAYER_REGEN_ENABLED and the compile inputs is released. aura: the
    -- UNIT_AURA registration ("group", "player" or false); weapon: the weapon
    -- events are registered; owed: what the combat end owes ("compile",
    -- "bags", "roster" set to true), emptied by every compile.
    listen = { "suspended", "dead", "aura", "weapon", "owed", "spellPass", "refreshOwed", "watchTaxi", "landing", "petHappiness", "petAlive" },
    -- The reminder list and its evaluation (Controller, Entries). entries:
    -- the compiled list; poisonStates: one record per Rogue poison group;
    -- hasAura, hasFood and hasWeapon: the event groups the list needs;
    -- needsFullRefresh: the next evaluation re-reads every entry;
    -- countsDirty: the item counts are read again; thresholdAt: the
    -- deadline of the pending advance warning (a context wait).
    list = { "entries", "poisonStates", "hasAura", "hasFood", "hasWeapon", "needsFullRefresh",
        "countsDirty", "thresholdAt" },
    -- The secure frames (Controller, Alerts, Cursor). host and its buttons;
    -- preview: the Edit Mode label, previewShown its shown state, previewing
    -- while Edit Mode shows every entry; mask: the bit mask of the shown
    -- buttons (nil repaints); shown: how many show, without the dismissed
    -- ones; layout: the layout settings applied last;
    -- newAlert: a newly shown reminder still owes its sound; dismissed: the
    -- reminders the player hid until the next reload (Alerts).
    view = { "host", "buttons", "preview", "previewShown", "previewing", "mask", "shown", "layout", "newAlert",
        "dismissed", "allowed", "borderInset", "borderScaleChanged", "afterUpdate", "selfBuffButton", "buffKeyEnabled" },
    -- Following the cursor (Cursor): the OnUpdate driver (it runs while the
    -- host follows) and whether the host left its saved anchor.
    cursor = { "driver", "displaced" },
    -- Named anchor following (Anchors): probes watch geometry outside combat.
    anchor = { "target", "probes", "driver", "changed", "placing" },
    -- The optional single-unit aura watcher (TargetedAura).
    targeting = { "entry", "frame" },
    -- The known food auras (Readers): ids holds one snapshot per aura
    -- instance; known is true after a rescan (nil or false: one is owed);
    -- scanKeys is the rescan's reused key list.
    food = { "ids", "known", "scanKeys" },
    -- The automatic consumable picks of the last compile (Entries): the
    -- flask, rune, oil and food picked (false for none), whether the map
    -- potion or sleeping bag was in the bags, the last food picked, whether
    -- the player stood on a potion map and whether item or spell data the
    -- compile asked for had not arrived yet (pending). Each owner waits for
    -- at most one map potion item ID (pendingPotion). Forever also keeps its
    -- selected item picks and the current Sacrifice or summon action.
    stock = { "flask", "rune", "oil", "food", "potion", "sleepingBag", "lastFood", "onPotionMap",
        "pendingPotion", "pending", "forever", "sacrifice" },
    -- The group (Group). settings: the group options of the last roster
    -- read; buffers: the two roster buffers; units and unitList: the member
    -- set and the member events' unit filter ("player" first); classes: the
    -- classes in the group; manaUnits: Forever members who benefit from
    -- Intellect and Spirit; listChanged: the member events need the new
    -- list; presence: main buff per member; extraPresence: extra buffs per
    -- aura family and member; soulstonePresence,
    -- beaconLightPresence and beaconFaithPresence: the player's own aura per
    -- member, with soulstoneKnown, beaconLightKnown and beaconFaithKnown;
    -- allies: an ally class reminder reads the members' auras (last roster
    -- read); allyStates: the player's own aura per member for each ally class
    -- reminder, by catalog key; dirty, rosterDirty and pass (a context job):
    -- the coalesced member pass. range: proven range by ally token, present
    -- only while the range filter is listening; rangePass (a context job) and
    -- rangeMoved: its look at the roster after a range event, and whether
    -- another event came during the wait; rangeProbes: the reminders' spells
    -- that prove range where the client withholds the distance.
    group = { "thornsSpell", "thornsMissing",
        "settings", "buffers", "units", "unitList", "classes", "listChanged", "presence", "extraPresence", "extraBuffs", "manaUnits",
        "soulstonePresence", "beaconLightPresence", "beaconFaithPresence", "soulstoneKnown",
        "beaconLightKnown", "beaconFaithKnown", "allies", "allyStates", "dirty", "rosterDirty", "pass", "range",
        "rangePass", "rangeMoved", "rangeProbes", "buff" },
    -- The notice lines below the buttons (Special, Group): one field per
    -- notice (Special's NOTICES), the shown set (mask), its text and label, the
    -- summon that may teach a demon look (summonDemon, summonAt, summonPet).
    notices = { "recuperate", "checkGem", "missingGem", "tankThorns",
        "petPassive", "petUnhappy", "healthstoneMissing", "soulstoneMissing", "beaconMissing", "wrongDemon",
        "mask", "text", "label", "summonDemon", "summonAt", "summonPet" },
    -- Where the player is (Preparation): the instance type (false while
    -- unreadable), the content setting key, whether a keystone has not
    -- started yet (preKey), the keystone's time limit and whether it started,
    -- and whether nothing shows here (hidden: unreadable, an arena or
    -- battleground that is off, or resting with "Hide while resting" on).
    environment = { "instanceType", "key", "preKey", "keystoneSeconds", "challengeStarted", "hidden" },
    -- The ready check note and its separate native mana rows share a hide
    -- timer. The cached curve depends only on the configured percentage.
    readyCheck = { "label", "action", "wrapped", "enabled", "manaLabels", "manaCurve", "manaLimit",
        "hasManaText", "manaSlots", "details" },
    -- The options stage owns a separate entry buffer and selection snapshot;
    -- no menu drawing uses the live controller's mutable list or view.
    menuPreview = { "buffer", "settings" },
    -- Optional raid buff coverage: reused rows and per-member snapshots,
    -- plain display buttons, sample mode and the personal row's top offset.
    raid = { "rows", "pool", "buttons", "sample", "offset", "update", "namesOwner" },
}

-- Gives an owner (the module, or a test's owner) one empty table per concern.
function R.NewState(owner)
    for concern in pairs(R.STATE) do owner[concern] = {} end
    return owner
end
