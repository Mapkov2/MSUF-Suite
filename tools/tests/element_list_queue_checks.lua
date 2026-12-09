-- The parts list builds the rows that can show with a layout and the rest over the next frames (panel.queue in
-- Menu/ElementList.lua). Offline frames are 20 px high, lower than one row, so a page's own list builds whole here.
-- These cases build more lists on the page list's model: a whole one (the reference) and lists whose clip holds a
-- few rows. Run by suite_editor_shell_contract.lua and suite_nameplates_shell_contract.lua with their page open:
--   (a) the first layout builds the rows that can show, in their places, and few more, and counts every part (the
--       headers as the whole build);
--   (b) the queue (a child of the list: it pauses with the page) waits for the frame after the click, and its last
--       frame lays the list out as the whole build: rows, model order, places, heights, content height, names,
--       switches, status words, reasons and the keys' order;
--   (c) the list's search, a jump to a part (Reveal, RevealSwitch) and the keys build every queued row first; after
--       a followed selection its row is in view and every row the view shows stands in place; a row built while
--       the preview hovers its element carries the mark (List.Link).
local c = ...
local P, widgets, page, Check, label = c.P, c.widgets, c.panel, c.Check, c.label
local List = P.ElementList
local LIST = page.model.LIST
local ROWS = 8
local lists = {}

local function Model(current)
    return setmetatable({ Current = function() return current end }, { __index = page.model })
end

-- A list on the page's model whose clip is `rows` rows high (nil: lower than one row, the whole build).
local function Build(rows, current)
    local ui = setmetatable({}, { __index = page.ui })
    local panel = List.Build(page:GetParent(), ui, Model(current), page.texts)
    panel.clip:SetWidth(page.clip:GetWidth())
    panel.clip:SetHeight(rows and rows * (panel.options.rowHeight or 22) or 1)
    List.Layout(panel)
    lists[#lists + 1] = panel
    return panel
end

local function Whole(panel, what)
    Check(#panel.rows == #LIST and not panel.queue:IsShown(), ("%s: %s left rows queued"):format(label, what))
end

local function Same(a, b, what)
    Check(a == b, ("%s: %s differs from the whole build (%s, %s)"):format(label, what, tostring(a), tostring(b)))
end

local function SameRow(row, other)
    local key = row.def.key
    Same(other:IsShown(), row:IsShown(), key .. " shown")
    if row:IsShown() then
        Same(other.listY, row.listY, key .. " place")
        Same(other:GetHeight(), row:GetHeight(), key .. " height")
    end
    Same(other.text:GetText(), row.text:GetText(), key .. " name")
    Same(other.status:GetText(), row.status:GetText(), key .. " status")
    Same(other.switch and other.switch.on, row.switch and row.switch.on, key .. " switch")
    Same(other.reason, row.reason, key .. " reason")
end

local function SameHeaders(reference, panel, when)
    for id, header in pairs(reference.headers) do
        local other = panel.headers[id]
        Same(other:IsShown(), header:IsShown(), when .. " header " .. id)
        Same(other.count:GetText(), header.count:GetText(), when .. " count of " .. id)
    end
end

local reference = Build(nil)
Whole(reference, "a clip lower than one row")

-- Every row the view of `panel` shows stands in its place (the whole build's).
local function ViewBuilt(panel, when)
    local top = panel.offset or 0
    local bottom = top + panel.clip:GetHeight()
    for _, row in ipairs(reference.order) do
        if row.def and row.listY < bottom and row.listY + row:GetHeight() > top then
            local other = panel.rowByKey[row.def.key]
            Check(other and other:IsShown() and other.listY == row.listY,
                ("%s: %s can show %s but waits"):format(label, row.def.key, when))
        end
    end
end

-- (a) the first layout
local queued = Build(ROWS)
Check(#queued.rows <= ROWS, ("%s: the first layout built %d rows for %d that can show"):format(label, #queued.rows, ROWS))
Same(queued.queue:IsShown(), #queued.rows < #LIST, "the queue's state")
Check(queued.queue:GetParent() == queued, label .. ": the queue does not pause with the list")
SameHeaders(reference, queued, "while rows wait:")
ViewBuilt(queued, "at the first layout")

-- Runs the queue's frames after the click's frame until it ends; returns how many it took.
local function Drain(panel)
    local NextRows, frames = panel.queue:GetScript("OnUpdate"), 0
    while panel.queue:IsShown() and frames < 10 do
        widgets:AdvanceTime(0.02)
        NextRows(panel.queue, 0.02)
        frames = frames + 1
    end
    Whole(panel, "the queue")
    return frames
end

-- The rows in the model's order, as the whole build keeps them.
local function SameOrder(panel, when)
    for index, row in ipairs(reference.rows) do Same(panel.rows[index] and panel.rows[index].def, row.def, when .. index) end
end

-- (b) the queue's frames
local built = #queued.rows
queued.queue:GetScript("OnUpdate")(queued.queue, 0)
Same(#queued.rows, built, "the rows built in the click's frame")
local frames = Drain(queued)
SameOrder(queued, "row ")
for index, row in ipairs(reference.rows) do
    if queued.rows[index] then SameRow(row, queued.rows[index]) end
end
Same(queued.contentHeight, reference.contentHeight, "the content height")
Same(#queued.order, #reference.order, "the keys' row count")
for index, row in ipairs(reference.order) do Same(queued.order[index] and queued.order[index].def, row.def, "key " .. index) end
SameHeaders(reference, queued, "after the queue:")

-- (c) the paths that need a queued row
local last = LIST[#LIST]
if page.find then
    local search = Build(ROWS)
    local box = search.find.box
    box:SetText("a")
    box:GetScript("OnTextChanged")(box)
    Whole(search, "the list's search")
    box:SetText("")
    box:GetScript("OnTextChanged")(box)
end
if last and page.options.fold then
    local reveal = Build(ROWS)
    List.Reveal(reveal, last)
    Whole(reveal, "a jump to the last part")
    local switch = Build(ROWS)
    List.RevealSwitch(switch, last.key)
    Whole(switch, "a jump to the last part's switch")
end
if last and page.keys then
    local keys = Build(ROWS)
    List.Link(keys, last)
    keys.keys:GetScript("OnEditFocusGained")(keys.keys)
    Whole(keys, "the keys")
    local hovered = keys.rowByKey[last.key]
    Check(hovered and hovered.linked:IsShown(), label .. ": a row built during the preview's hover lost its mark")
    keys.keys:GetScript("OnEditFocusLost")(keys.keys)
end
local parts = {}
for _, row in ipairs(reference.order) do
    if row.def then parts[#parts + 1] = row end
end
local deep = parts[math.ceil(#parts / 2)]
if deep and page.options.fold then
    local followed = Build(ROWS, deep.def)
    local row = followed.rowByKey[deep.def.key]
    Check(row and row:IsShown(), label .. ": the followed part's row was not built")
    if row then
        local top = followed.offset or 0
        Check(row.listY >= top and row.listY + row:GetHeight() <= top + followed.clip:GetHeight(),
            label .. ": the followed part's row is out of view")
    end
    ViewBuilt(followed, "after a followed selection")
    -- The rows above the followed one built in the groups' order: the queue's end puts them in the model's.
    Drain(followed)
    SameOrder(followed, "after a followed selection, row ")
end
for _, panel in ipairs(lists) do panel:Hide() end
print(("ok element list queue %s: %d rows, %d at the first layout, the rest in %d frames"):format(label, #LIST, built,
    frames))
