local _, P = ...
-- The exact size fields of the selected element, under the Chat preview's
-- selection bar (pattern v2: sizes are edited in the preview only; X / Y are
-- the selection bar's own fields). Number fields (value box, - and +), never
-- sliders; the same keys, limits and writes as the grips
-- (ChatEditorPreview.lua): W / H of the window, input line, tab strip,
-- sidebar, bubbles and messenger, Font size of a message line or a tab
-- (Menu/PreviewFields.lua: its columns, units in the labels, a reset per field). A size of 0 (Blizzard's / automatic) and the
-- window while its size lock is off show "Auto" and edit from the drawn size;
-- writing the window's size turns the lock on in the same write (as MSUF Edit
-- Mode does) and keeps the other side as drawn.
local Properties, ID = {}, "chat"
P.ChatPreviewProperties = Properties
local Tr = P.Tr
local LABELS = { width = "Width", height = "Height", font = "Font size" }

local function Meta(handle)
    local id = handle and P.ChatEditorPreview.HandleId(handle)
    return id and P.ChatPreviewMeta.handles[id] or nil
end

-- The fields of a handle: { field, key, resize, handle } in order W, H, font.
function Properties.Fields(chat, handle)
    local meta, list = Meta(handle), {}
    local resize = meta and meta.resize
    if not resize then return list end
    local Preview = P.ChatEditorPreview
    local tab = handle.spec.prefix == "tab"
    local strip = tab and handle.region == chat.parts.tabGroup
    local fontOnly = handle.spec.prefix == "messageText" or tab and not strip
    local fields = fontOnly and { "font" } or strip and { "height" } or { "width", "height", "font" }
    for _, field in ipairs(fields) do
        local key = Preview.ResizeKey(resize, field)
        if key then list[#list + 1] = { field = field, key = key, resize = resize, handle = handle } end
    end
    return list
end

local function Unlocked(resize) return resize.lock ~= nil and not P.Get(ID, resize.lock) end

local function Drawn(entry)
    local handle = entry.handle
    if entry.field == "font" then
        local _, size = P.ChatEditorPreview.FontRegion(handle):GetFont()
        return size or 0
    end
    return entry.field == "width" and handle:GetWidth() or handle:GetHeight()
end

-- Automatic: a size of 0 (Blizzard's) or the window while its size lock is off.
local function Automatic(entry)
    local module, rule = P.ChatEditorPreview.Key(entry.key)
    return (tonumber(P.Get(module, rule)) or 0) <= 0 or Unlocked(entry.resize)
end

-- The value a field shows: the stored size, else the drawn one.
function Properties.Read(entry)
    if Automatic(entry) then return math.floor((Drawn(entry) or 0) + .5) end
    local module, rule = P.ChatEditorPreview.Key(entry.key)
    return tonumber(P.Get(module, rule)) or 0
end

local function Writable(chat, entry)
    local handle = chat.viewport._selectedHandle
    return handle == entry.handle and handle:IsVisible() and not chat.inCombat
        and P.ChatEditorPreview.CanResizeKey(entry.resize, entry.key)
end

local function Write(chat, entry, value)
    if not Writable(chat, entry) then return false end
    local sizes = { [entry.key] = (P.ChatEditorPreview.Clamp(entry.key, value)) }
    -- Taking the window's size over (lock off): the other side keeps its drawn size.
    if Unlocked(entry.resize) then
        local other = entry.field == "width" and "height" or "width"
        local key = entry.resize[other]
        if key then sizes[key] = math.floor((other == "width" and entry.handle:GetWidth() or entry.handle:GetHeight()) + .5) end
    end
    return P.ChatEditorPreview.WriteSizes(entry.resize, sizes)
end

local function Field(chat, entry)
    local bar, id = chat.properties, entry.key .. "|" .. entry.field
    local field = bar.fields[id]
    if not field then
        local module, name = P.ChatEditorPreview.Key(entry.key)
        local data = P.PreviewFields.Rule(module, name, { label = Tr(LABELS[entry.field]),
            unit = P.PreviewFields.UnitOf(entry.key),
            get = function(own) return Properties.Read(own.entry) end,
            set = function(value, own) return Write(chat, own.entry, value) end,
            enabled = function(own) return Writable(chat, own.entry) == true end,
            auto = function(own) return Automatic(own.entry) and Properties.Read(own.entry) or nil end })
        data.entry, data.keys = entry, { entry.key }
        field = bar:Field(id, data)
    end
    field.entry = entry
    return field
end

function Properties.Build(chat)
    chat.properties = P.PreviewFields.New(chat.ctx, chat.header, { columns = P.PreviewFields.Columns })
end

-- After every selection change and paint: the selected element's fields under the selection bar.
function Properties.Refresh(chat)
    local bar = chat.properties
    if not bar then return end
    local handle = chat.viewport._selectedHandle
    local list = handle and handle:IsVisible() and Properties.Fields(chat, handle) or {}
    local ids = {}
    for index, entry in ipairs(list) do ids[index] = Field(chat, entry).id end
    local selection = chat.selection
    bar:ClearAllPoints()
    if selection and selection.inlineHeight and selection:IsShown() and #ids == 1 then
        bar:SetPoint("TOPLEFT", selection, "TOPLEFT", 92, -4)
        chat.fieldsHeight = 0
        bar:ShowFields(ids, chat.width - 482)
    else
        if selection and selection:IsShown() then bar:SetPoint("TOPLEFT", selection, "BOTTOMLEFT", 0, -4)
        else
            local chips = chat.showMeRow
            local gap = chips and chips:IsShown() and chips:GetHeight() + 8 or 0
            bar:SetPoint("TOPLEFT", chat.viewport, "BOTTOMLEFT", 0, -8 - gap)
        end
        chat.fieldsHeight = bar:ShowFields(ids, chat.width)
    end
    if chat.onFields then chat.onFields() end
end

-- The value box of a key while its element is selected ("Select in preview" focuses it).
function Properties.FieldFor(chat, key)
    local bar = chat.properties
    if not bar then return nil end
    for id, field in pairs(bar.fields) do
        if field.entry.key == key then
            local box = bar:BoxFor(id)
            if box then return box end
        end
    end
end
