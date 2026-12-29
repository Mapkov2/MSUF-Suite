local _, P = ...
local Page, Suite, Tr = P.CDMPage, P.Suite, P.Tr
local ID, CDM = Page.ID, Suite.CDM
local T = P.T
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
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

-- Only the options page needs the roster. Resolve names when the tooltip
-- opens so renamed custom bars appear without caching display strings.
local function Overrides(lines)
    local config, count = P.S.Config(ID), 0
    for _, info in ipairs(CDM.SLOTS) do
        local slot = info.key
        local zoom = config[CDM.KEYS[slot].zoom]
        if zoom and zoom ~= CDM.INHERIT_ZOOM and Page.Listed(slot) then
            count = count + 1
            if lines then
                local name = info.custom and Page.BarName(slot) or Page.ShortName(slot)
                lines[count] = name .. "  " .. zoom .. "%"
            end
        end
    end
    if config.assistIconZoom and config.assistIconZoom ~= CDM.INHERIT_ZOOM then
        count = count + 1
        if lines then lines[count] = Tr("Assisted icon") .. "  " .. config.assistIconZoom .. "%" end
    end
    return count
end
function Page.ZoomInfo(parent)
    local info = CreateFrame("Frame", nil, parent)
    local text = T.Font(info, "GameFontHighlightSmall", "", T.colors.accent)
    text:SetPoint("CENTER")
    info:SetHeight(18)
    info:EnableMouse(true)
    info:SetScript("OnEnter", function(self)
        local lines = {}
        Overrides(lines)
        Page.ShowTip(self, Tr("Icon Zoom"), Tr("Bars with their own zoom ignore changes to All bars."), table.concat(lines, "\n"))
    end)
    info:SetScript("OnLeave", Page.HideTip)
    function info:Refresh()
        local count = Overrides()
        if self.count == count then return end
        self.count = count
        P.SetTranslatedText(text, Tr("Overrides (%d)"):format(count))
        self:SetWidth(math.ceil(text:GetStringWidth() or 0) + 8)
    end
    info:Refresh()
    return info
end

-- These two controls edit the same catalog settings as the shared home.
-- Leave them outside Keys: picking or restoring a palette keeps both values.
local function Percent(value) return value .. "%" end
local function Slider(ctx, parent, key)
    return P.LookPage.Slider(ctx, parent, { id = ID, key = key, page = Page.PAGE, text = Percent,
        info = key == "globalZoom" and Page.ZoomInfo or nil })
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
        cell = { edge = frame.group:CreateTexture(nil, "BORDER"),
            icon = frame.group:CreateTexture(nil, "ARTWORK") }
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
    local config = P.S.Config(ID)
    values = values or config
    if not frame.group then
        frame.cells = {}
        frame.group = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
        frame.group:SetPoint("CENTER")
        frame.group:SetSize(230, 100)
    end
    -- Compress the change in the small tiles so even the largest setting
    -- fits. The live preview alongside them uses the real dimensions.
    local fit = math.min(1, math.max(80, frame:GetWidth()) / 292, math.max(60, frame:GetHeight()) / 125)
    frame.group:SetScale(fit * (1 + (config.globalScale - 100) / 200))
    local index = 0
    for line, sample in ipairs(samples) do
        local slot, count = sample[1], #sample - 1
        local entries = sample.entries
        local keys = CDM.KEYS[slot]
        local zoom = CDM.IconZoom(config[keys.zoom], config.globalZoom)
        local border = config[keys.showIconBorder] and config[keys.border] > 0
        local crop = CDM.IconCrop(zoom, border, keys.cooldownDuration and config[keys.cooldownDuration])
        local size = line == 2 and 34 or 23
        local stride = size + 4
        for n = 1, count do
            index = index + 1
            local cell = Cell(frame, index)
            local glow = line == 2 and n == 3 and config[keys.readyGlow]
            cell.edge:SetShown(border or glow or false)
            if border or glow then cell.edge:SetColorTexture(P.RGB(values[keys[glow and "glowColor" or "borderColor"]])) end
            cell.edge:SetSize(size + (glow and 6 or 2), size + (glow and 6 or 2))
            cell.edge:SetPoint("CENTER", frame.group, "CENTER", (n - (count + 1) / 2) * stride, (2 - line) * 36)
            cell.icon:SetPoint("CENTER", cell.edge, "CENTER")
            cell.icon:SetSize(size, size)
            cell.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
            local entry = entries and entries[n]
            if entry then Page.SetIcon(cell.icon, entry.texture) else cell.icon:SetTexture(sample[n + 1]) end
            if n == 2 or n == 5 then
                cell.text = cell.text or frame.group:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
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
            if Page.Listed(info.key) and Page.Relevant(info.key, suffix) then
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
            if Page.Listed(info.key) and Page.Relevant(info.key, suffix) then values[CDM.KEYS[info.key][suffix]] = on end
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
        id = ID, page = Page.PAGE, scope = "All bars", columns = 2, stone = true, extraKey = "palette",
        title = "Pick a look for all cooldown bars", caption = "Changes border, glow, bars and text colors. Your spells stay.",
        looks = cards, keys = Keys, values = Values, paint = PaintCard, pictureHeight = 126,
        controls = function(parent)
            return { Slider(ui.ctx, parent, "globalScale"), Slider(ui.ctx, parent, "globalZoom") }
        end,
        rows = {
            { kind = "chips", title = "Bars on my screen", compact = true, items = bars },
            { kind = "chips", title = "On every icon", items = {
                Every("Cooldown numbers", "cdText"), Every("Stacks", "stackText"), Every("Keybinds", "keybind"),
                Every("Glow when ready", "readyGlow"), Every("Gray on cooldown", "desat"),
            } },
            P.ShapeRow(ID),
        },
        wide = { title = "For all cooldown bars", caption = "font, global cooldown, animation, Blizzard's bars",
            click = function() Page.OpenHome("general", "all") end },
    })
    ui.looks.frame:HookScript("OnShow", function() Page.RefreshLooks(ui) end)
end
