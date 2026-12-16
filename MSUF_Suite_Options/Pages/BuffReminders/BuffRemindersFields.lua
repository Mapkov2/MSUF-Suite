local _, P = ...
-- The exact fields under the Buff Reminders preview (owner rule: a size and a place are edited in the preview bar,
-- never as sliders in the inspector) in the shared fields of every editor page (Menu/PreviewFields.lua: columns, the
-- changed mark with its reset, the combat lock). They follow the selected part, the settings the registry flags as
-- geometry (BuffRemindersRegistryData.lua): Icon look: Icon size; Item count: Count size, Count X, Count Y;
-- Position: X, Y and the two cursor offsets. The preview draws the icon row, not the screen, so it has no grips: these
-- fields are where the numbers are typed (Edit Mode drags the live reminders). Built on the first selection and kept;
-- nothing per frame.
local Tr = P.Tr
local ID = "buffReminders"
local GAP = 8
local Fields = {}
P.BuffRemindersFields = Fields
local LABELS = { size = "Icon size", countSize = "Count size", countX = "Count X", countY = "Count Y", x = "X", y = "Y",
    cursorOffsetX = "Cursor X", cursorOffsetY = "Cursor Y" }

local function Data(entry) return P.PreviewFields.Rule(ID, entry.key, { label = Tr(LABELS[entry.key]) }) end

-- The selected part's geometry settings in registry order (a tile or a list home has none).
local function Plan(ui)
    local entries = {}
    for _, entry in ipairs(ui.inspectedKey and P.PreviewFields.PartKeys(P.EditorRegistry.Module(ID), ui.inspectedKey, "all") or {}) do
        entry.id = entry.key
        entries[#entries + 1] = entry
    end
    return entries
end

-- The bar stands over the preview's caption at the bottom of its column.
function Fields.New(ctx, parent, caption)
    local bar = P.PreviewFields.New(ctx, parent, { columns = P.PreviewFields.Columns })
    bar:SetPoint("BOTTOMLEFT", caption, "TOPLEFT", 0, GAP)
    return bar
end

-- Shows the selected part's fields `width` wide (the bar hides itself while there are none).
function Fields.Show(view, width)
    return view.fields:Show(Plan(view.shell), Data, width)
end
