local _, P = ...
local Page, Suite, Tr = P.CDMPage, P.Suite, P.Tr
local ID, CDM = Page.ID, Suite.CDM
local cards = {
    { key = "midnightDark", name = "Midnight Dark" },
    { key = "midnight", name = "Midnight Blue" },
    { key = "cleanModern", name = "Clean Modern" },
    { key = "classColor", name = "Class Style", note = "Your class color" },
    { key = "foreverGlass", name = "MSUF Forever" },
}
local function Values(key)
    local values = {}
    Suite.SuiteLooks.ApplyToConfig(ID, values, key)
    if next(values) then return values end
end
local keys
local function Keys()
    if not keys then
        keys = {}
        for key in pairs(Values("midnightDark")) do keys[#keys + 1] = key end
    end
    return keys
end

-- Use the selected character's icons. While the catalog is cold the same
-- compact three rows use the game's stock ability textures.
local samples = {
    { "buf", 132333, 132337, 132341, 133045, 132346 },
    { "ess", 132355, 135358, 132347, 132369, 132345, 132223 },
    { "uti", 132223, 132326, 132343, 132337, 134951, 132346, 136012 },
}
local function Cell(frame, index)
    local cell = frame.cells[index]
    if not cell then
        cell = { edge = frame:CreateTexture(nil, "BORDER"), icon = frame:CreateTexture(nil, "ARTWORK") }
        cell.icon:SetTexCoord(Page.CROP_MIN, Page.CROP_MAX, Page.CROP_MIN, Page.CROP_MAX)
        frame.cells[index] = cell
    end
    return cell
end
local function PaintCard(card, frame, values)
    if card.key == "current" then
        for _, sample in ipairs(samples) do
            sample.entries = P.S.CooldownManagerBarEntries and Page.Entries(sample[1]) or nil
        end
    end
    values = values or P.S.Config(ID)
    frame.cells = frame.cells or {}
    local width = math.max(80, frame:GetWidth() or 0)
    local scale = math.min(1, width / 246)
    local index = 0
    for line, sample in ipairs(samples) do
        local slot, count = sample[1], #sample - 1
        local entries = sample.entries
        local size = (line == 2 and 34 or 23) * scale
        local stride = size + 4
        for n = 1, count do
            index = index + 1
            local cell = Cell(frame, index)
            local glow = line == 2 and n == 3
            local color = values[CDM.KEYS[slot][glow and "glowColor" or "borderColor"]]
            cell.edge:SetColorTexture(P.RGB(color))
            cell.edge:SetSize(size + (glow and 6 or 2), size + (glow and 6 or 2))
            cell.edge:SetPoint("CENTER", frame, "CENTER", (n - (count + 1) / 2) * stride, (2 - line) * 36 * scale)
            cell.icon:SetPoint("CENTER", cell.edge, "CENTER")
            cell.icon:SetSize(size, size)
            local entry = entries and entries[n]
            if entry then Page.SetIcon(cell.icon, entry.texture) else cell.icon:SetTexture(sample[n + 1]) end
            if n == 2 or n == 5 then
                cell.text = cell.text or frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
                cell.text:SetPoint("CENTER", cell.edge, "CENTER")
                cell.text:SetTextColor(P.RGB(line == 1 and values.stackColor or values.cdColor))
                cell.text:SetText(line == 1 and "3" or n == 2 and "6" or "14")
            end
        end
    end
end

local function Every(name, suffix)
    local function Get()
        local first
        for _, info in ipairs(CDM.SLOTS) do
            if Page.Relevant(info.key, suffix) then
                local value = P.Get(ID, CDM.KEYS[info.key][suffix])
                if first ~= nil and first ~= value then return "mixed" end
                first = value
            end
        end
        return first
    end
    local function Set(on)
        local values = {}
        for _, info in ipairs(CDM.SLOTS) do
            if Page.Relevant(info.key, suffix) then values[CDM.KEYS[info.key][suffix]] = on end
        end
        P.WithHistory(Tr("All bars, %s: %s"):format(Tr(name), Tr(on and "On" or "Off")), "suite:" .. ID .. "." .. suffix,
            function() return P.SetMany(ID, values) end, "provider:MSUF_Suite")
    end
    return { name = name, get = Get, set = Set }
end

local function BarChip(slot)
    return { name = Page.ShortName(slot), slot = slot,
        get = function() return Page.IsOn(slot) end,
        set = function(on) Page.SetBarEnabled(slot, on) end }
end

-- A custom slot can enter or leave the roster after the look page was built.
-- Keep the original chip widgets and let the shared page lay out the visible ones.
function Page.RefreshLooks(ui)
    local page = ui.looks
    if not page or not page.active or not page.built then return end
    local row = page.rows[1]
    row.pool = row.pool or row.items
    local count, changed = 0, false
    for _, chip in ipairs(row.pool) do
        local slot = chip.item.slot
        local shown = Page.Listed(slot)
        if chip:IsShown() ~= shown then chip:SetShown(shown) end
        if shown then
            count = count + 1
            local label = Page.ShortName(slot)
            if chip.text:GetText() ~= label then P.SetTranslatedText(chip.text, label) changed = true end
            if row.items[count] ~= chip then changed = true end
        end
    end
    if changed or count ~= #row.items then
        row.items = {}
        for _, chip in ipairs(row.pool) do
            if chip:IsShown() then row.items[#row.items + 1] = chip end
        end
        page:Layout()
    end
    page:Refresh()
end

function Page.AttachLooks(ui)
    local bars = {}
    for _, info in ipairs(CDM.SLOTS) do bars[#bars + 1] = BarChip(info.key) end
    ui.looks = P.LookPage.AttachShell(ui, {
        id = ID, page = Page.PAGE, scope = "All bars", columns = 2, stone = true,
        title = "Pick a look for all cooldown bars", caption = "Changes border, glow, bars and text colors. Your spells stay.",
        looks = cards, keys = Keys, values = Values, paint = PaintCard,
        rows = {
            { kind = "chips", title = "Bars on my screen", compact = true, items = bars },
            { kind = "chips", title = "On every icon", items = {
                Every("Cooldown numbers", "cdText"), Every("Stacks", "stackText"), Every("Keybinds", "keybind"),
                Every("Glow when ready", "readyGlow"), Every("Gray on cooldown", "desat"),
            } },
        },
        wide = { title = "For all cooldown bars", caption = "font, global cooldown, animation, Blizzard's bars",
            click = function() Page.OpenHome("general", "all") end },
    })
    ui.looks.frame:HookScript("OnShow", function() Page.RefreshLooks(ui) end)
end
