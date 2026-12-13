local _, P = ...
-- What the Bags preview edits (Suite editor pattern v2). Data only, read by the
-- shared preview tools (Menu/PreviewResize.lua, PreviewLayerMenu.lua,
-- PreviewMotion.lua) and the registry contract; nothing here runs per frame.
--
-- handles[id]: one preview handle, named after its field in BagsPreview.lua's
--   preview table (ui.bagsPreview) or, for "slot.*", on every sample slot.
--   part: the registry part it selects. samples: the samples it shows in.
--   move: the screen position keys (x, y), the *Moved flag a drag sets and a
--     "Reset position" writes false, and the MSUF Edit Mode mover. The preview
--     shows the window, not the screen: X/Y are numbers in the selection bar.
--   resize: per axis (size, width, height) the key, the edge that stays put
--     (grow), where min and max come from, the step and the keys the runtime
--     grip writes with it. Text sizes are sizes of a label on the slot: their
--     grip sits on a frame laid over the drawn text (BagsPreviewFields.TextProxy);
--     a part with two texts (keystone) takes the grip on the text clicked or
--     selected (BagsPreviewPane PartFrame).
--   Every handle is a click target that selects its part (a slot's text, arrow
--   or badge selects that detail's part: BagsPreview.lua SlotPart).
--   layer: keys that set a draw layer (Bags has none).
-- motion: the samples that animate like the game, with the runtime timing
--   (played by BagsPreviewMotion.lua; preview = false: not drawn yet).
local Meta = { samples = { "bags", "bank" }, handles = {}, motion = {} }
P.BagsPreviewMeta = Meta

local SCREEN = "screen: UIParent, offsets from its bottom right (WindowResize.lua:228-232)"
local SUITE_GRIP = "autoSizeWindow=false panelFullHeight=false windowMoved=true windowX windowY (WindowResize.lua:231-232)"

Meta.handles.window = { part = "window", frame = "window", samples = "bags",
    move = { x = "windowX", y = "windowY", moved = "windowMoved", editMode = "combined", space = SCREEN },
    resize = {
        size = { key = "windowScale", grow = "TOPLEFT", min = "rule", max = "rule, clamped to fit the screen",
            step = .01, grip = "scaleGrip", view = "Blizzard grid", source = "WindowResize.lua:139-176,205-214",
            writes = "windowMoved=true windowX windowY" },
        width = { key = "inventoryColumns", grow = "TOPLEFT", cell = 40, min = "rule; BagPresentation.Resize minimum",
            max = "rule; BagPresentation.Resize maximum", step = 1, grip = "resizeGrip", view = "Suite views",
            source = "WindowResize.lua:186-235", writes = SUITE_GRIP },
        height = { key = "inventoryRows", grow = "TOPLEFT", cell = 40, min = "rule; BagPresentation.Resize minimum",
            max = "rule; BagPresentation.Resize maximum", step = 1, grip = "resizeGrip", view = "Suite views",
            source = "WindowResize.lua:186-235", writes = SUITE_GRIP },
    } }
Meta.handles.caption = { part = "window", frame = "caption", samples = "bags" }
Meta.handles.title = { part = "window", frame = "title", samples = "bags bank" }
Meta.handles.viewButtons = { part = "window", frame = "viewButtons", samples = "bags" }
Meta.handles.nativeBackpack = { part = "window", frame = "nativeBackpack.frame", samples = "bags", view = "Blizzard grid" }
Meta.handles.scaleGrip = { part = "window", frame = "nativeBackpack.scaleGrip", samples = "bags", view = "Blizzard grid",
    grip = "window.size" }
-- The border's click targets are bands over its edges (BagsPreview.lua BuildBorder); selected, the whole window is outlined.
Meta.handles.edges = { part = "border", frame = "window", hit = "borderBands[*]", samples = "bags" }
Meta.handles.search = { part = "search", frame = "search", samples = "bags bank" }
Meta.handles.equipped = { part = "buttons", frame = "equipped", samples = "bags" }
Meta.handles.cleanup = { part = "buttons", frame = "cleanup", samples = "bags bank" }
Meta.handles.slots = { part = "items", frame = "slots[*]", samples = "bags bank" }
Meta.handles.nativeBackpackSlots = { part = "items", frame = "nativeBackpack.slots[*]", samples = "bags" }
Meta.handles.nativeBankSlots = { part = "items", frame = "nativeBank.slots[*]", samples = "bank" }
Meta.handles.groups = { part = "groups", frame = "groups[*].plate", samples = "bags bank" }
Meta.handles.pinned = { part = "pinned", frame = "pinned.plate", samples = "bags" }
Meta.handles.pinnedList = { part = "pinned", frame = "listView.pinnedTitle", samples = "bags" }
-- The list view's lines (BagsPreviewList.lua): the column titles, the rows, the group titles.
Meta.handles.listBand = { part = "list", frame = "listView.band", samples = "bags" }
Meta.handles.listRows = { part = "list", frame = "listView.rows[*]", samples = "bags" }
Meta.handles.listTitles = { part = "groups", frame = "listView.titles[*]", samples = "bags bank" }
Meta.handles.categories = { part = "sidebar", frame = "categories", samples = "bags" }
Meta.handles.free = { part = "freeSlots", frame = "free", samples = "bags bank" }
Meta.handles.freeJump = { part = "freeSlots", frame = "freeJump", samples = "bags bank" }
Meta.handles.session = { part = "sessionGold", frame = "session", samples = "bags" }
Meta.handles.sessionJump = { part = "sessionGold", frame = "sessionJump", samples = "bags" }
Meta.handles.finance = { part = "finance", frame = "finance", samples = "bags" }
Meta.handles.goldLabel = { part = "finance", frame = "chrome.goldLabel", samples = "bags" }
Meta.handles.goldJump = { part = "finance", frame = "goldJump", samples = "bags" }
Meta.handles.nativeBank = { part = "bank", frame = "nativeBank.frame", samples = "bank",
    move = { x = "bankWindowX", y = "bankWindowY", moved = "bankWindowMoved", editMode = "bank", space = SCREEN,
        client = "retail" },
    resize = { size = { key = "bankWindowScale", grow = "TOPLEFT", min = "rule", max = "rule", step = .01,
        client = "retail", source = "BankWindow.lua:88-103 (Edit Mode Size %)" } } }

-- Labels drawn on every sample slot, at the runtime's anchors.
local function SlotText(part, frame, key, point, source)
    Meta.handles[frame] = { part = part, frame = "slot." .. frame, samples = "bags bank",
        resize = { size = { key = key, grow = point, min = "rule", max = "rule", step = 1, text = true, source = source } } }
end
SlotText("itemLevel", "level", "itemLevelSize", "TOPRIGHT", "Bags.lua:122-140")
SlotText("itemCount", "count", "itemCountSize", "BOTTOMRIGHT", "SlotAppearance.lua; BagsPreview.lua PaintItem")
SlotText("upgradeTrack", "upgrade", "upgradeTextSize", "TOPLEFT", "InventoryDetails.lua:278,291")
SlotText("setName", "setName", "equipmentSetNameSize", "BOTTOM", "InventoryDetails.lua:278,290")
-- The keystone's level and dungeon tag (Retail; the sample's keystone: MSUF_Suite_Bags/Preview.lua).
SlotText("keystone", "keyLevel", "keystoneLevelSize", "CENTER", "InventoryDetails.lua:278,292")
SlotText("keystone", "keyMap", "keystoneDungeonSize", "BOTTOM", "InventoryDetails.lua:278,293")
Meta.handles.arrow = { part = "upgradeMarker", frame = "slot.arrow", samples = "bags" }
Meta.handles.bindBadge = { part = "bindBadge", frame = "slot.bindBadge", samples = "bags", client = "retail" }
Meta.handles.transmogBadge = { part = "transmog", frame = "slot.transmogBadge", samples = "bags" }
Meta.handles.petFood = { part = "petFood", frame = "slot.petFood", samples = "bags", client = "forever" }

-- The reagent bag's own window, left of the bag window (BagsPreviewReagent.lua);
-- like the bag and bank windows, its X/Y are selection-bar numbers.
Meta.handles.reagentWindow = { part = "reagentWindow", frame = "reagent.frame", samples = "bags",
    move = { x = "reagentWindowX", y = "reagentWindowY", moved = "reagentWindowMoved", editMode = "reagent",
        space = SCREEN } }

-- Samples that animate in the game. animationMode Off, reduced motion and
-- combat turn them off (Motion.lua:22-25). Only the resize ease needs the
-- shared throttled driver; the others are AnimationGroups (no Lua per frame).
-- nextPulse waits for the Previous/Next controls in the sample (not drawn).
Meta.motion = {
    { id = "openReveal", what = "slots and headers fade 0 -> 1, staggered by order (Full)",
        when = "animationMode, the view or the sample changes", timing = ".12 s Simple, .18 s Full + .018 s x min(order, 5)",
        source = "MSUF_Suite_Bags/Motion.lua:73-83", engine = "AnimationGroup" },
    { id = "tabTravel", what = "the view tab selection slides to the chosen tab", when = "inventoryView changes",
        timing = ".12 s Simple, .16 s Full", source = "MSUF_Suite_Bags/TabSelection.lua:71-99", engine = "AnimationGroup" },
    { id = "resizeEase", what = "the window eases to its new width and height (cubic ease-out)",
        when = "inventoryColumns, inventoryRows, autoSizeWindow or windowPresentation change",
        timing = ".12 s Simple, .16 s Full", source = "MSUF_Suite_Bags/WindowMotion.lua:31-77", engine = "driver" },
    { id = "nextPulse", what = "the Next button pulses (alpha 1 -> .7, bounce)", when = "rows or columns are limited",
        timing = ".75 s loop", source = "MSUF_Suite_Bags/Motion.lua:28-40,60-69", engine = "AnimationGroup",
        needs = "the Previous/Next controls drawn in the preview", preview = false },
    { id = "hoverFade", what = "tool buttons and tabs fade .7 -> 1 on hover", when = "hover",
        timing = ".12 s", source = "MSUF_Suite_Bags/Motion.lua:101-125", engine = "AnimationGroup" },
}
