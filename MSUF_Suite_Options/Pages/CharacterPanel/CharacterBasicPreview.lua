local _, P = ...
-- Live preview of Blizzard's Character / Inspect window in Basic mode (Classic, Modern Wide, List)
-- and Pure Blizzard (when Character Panel is turned off), plus miniature preset card pictures for
-- CharacterPanelLooks.lua. Cold path only: repaints on option/theme changes while shown.
local T, Tr = P.T, P.Tr
local Basic = {}
P.CharacterBasicPreview = Basic

local MAX_HEIGHT = 426
local COMPACT_W, COMPACT_H = 540, 424
local WIDE_W, WIDE_H = 760, 456
local LIST_W, LIST_H = 380, 456
local INSPECT_W, INSPECT_H = 338, 424
local EMPTY_ICON = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"

local QUALITY = {
    [2] = { .12, 1.00, .00 }, [3] = { .00, .44, .87 },
    [4] = { .64, .21, .93 }, [5] = { 1.00, .50, .00 },
}
local LEFT_SLOTS = {
    { 1, 4, 121, 95, "Ench. +", "4/8", 0, "Crystalline Helm" },
    { 2, 4, 121, nil, nil, "4/8", 2, "Earthen Amulet" },
    { 3, 4, 108, 88, "No ench.", "2/8", 0, "Emissary Mantle" },
    { 15, 4, 115, nil, "Ench. +", "MAX", 0, "Cloak of Grace" },
    { 5, 4, 124, 75, "Ench. +", "6/8", 0, "Primal Robes" },
    { 4, 2, nil, nil, nil, nil, 0, "Shirt" },
    { 19, 2, nil, nil, nil, nil, 0, "Tabard" },
    { 9, 4, 121, 92, "Ench. +", "MAX", 1, "Consecrated Cuffs" },
}
local RIGHT_SLOTS = {
    { 10, 4, 121, 82, "No ench.", "4/8", 0, "Consecrated Gloves" },
    { 6, 4, 111, 90, nil, "4/8", 1, "Empress Cord" },
    { 7, 4, 118, 70, "Ench. +", "5/8", 0, "Emissary Trousers" },
    { 8, 4, 115, 86, "Ench. +", "4/8", 0, "Nonconductive Socks" },
    { 11, 4, 111, nil, "Ench. +", "4/8", 2, "Ritual Bone Band" },
    { 12, 4, 121, nil, "Ench. +", "MAX", 2, "Earthen Ring" },
    { 13, 4, 124, nil, nil, "6/8", 0, "Brewterializer" },
    { 14, 4, 115, nil, nil, "4/8", 0, "Moxie Jug" },
}
local WEAPON_SLOTS = {
    { 16, 4, 124, 96, "Ench. +", "MAX", 0, "Bounding Baton" },
    { 17, 3, 108, nil, nil, nil, 0, "Off Hand" },
}
if P.Suite.Client.isForever then
    WEAPON_SLOTS[3] = { 18, 3, 102, nil, nil, nil, 0, "Ranged" }
end

local BLIZZ_PALETTE = {
    bg = { .10, .09, .08, .96 }, panel = { .15, .13, .11, .95 }, card = { .18, .16, .13, .95 },
    border = { .62, .50, .28, 1 }, accent = { .88, .72, .22, 1 }, title = { 1, .84, .20, 1 },
    text = { .95, .92, .85, 1 }, muted = { .75, .72, .65, 1 }, success = { .25, .86, .45, 1 },
    warning = { .96, .74, .22, 1 }, danger = { .92, .30, .32, 1 },
}

local function ThemeColor(engine, key, fallback)
    if engine and engine.Theme and engine.Theme.GetColor then
        local r, g, b, a = engine.Theme.GetColor(key)
        if r then return { r, g, b, a or 1 } end
    end
    return fallback
end

local function Palette(blizzardOnly)
    if blizzardOnly then return BLIZZ_PALETTE end
    local engine = P.SkinPageKit.LoadedEngine()
    local theme = engine and engine.DB and engine.DB.theme
    local solid = theme and theme.solidSurfaces == true
    local shellOpacity = not solid and theme and tonumber(theme.shellOpacity) or 1
    local bg = ThemeColor(engine, "background", { .04, .05, .07, .97 })
    local panel = ThemeColor(engine, "surface", { .07, .08, .10, .96 })
    local card = ThemeColor(engine, "card", { .09, .10, .13, .96 })
    bg = { bg[1], bg[2], bg[3], solid and 1 or (bg[4] or 1) * shellOpacity }
    panel = { panel[1], panel[2], panel[3], solid and 1 or panel[4] or 1 }
    card = { card[1], card[2], card[3], solid and 1 or card[4] or 1 }
    return {
        bg = bg,
        panel = panel,
        card = card,
        border = ThemeColor(engine, "border", { .22, .25, .30, .92 }),
        accent = ThemeColor(engine, "accentBright", { .36, .62, .98, 1 }),
        title = ThemeColor(engine, "title", { .95, .96, .99, 1 }),
        text = ThemeColor(engine, "text", { .92, .94, .98, 1 }),
        muted = ThemeColor(engine, "muted", { .65, .70, .77, 1 }),
        success = ThemeColor(engine, "success", { .26, .83, .57, 1 }),
        warning = ThemeColor(engine, "warning", { .90, .68, .25, 1 }),
        danger = ThemeColor(engine, "danger", { .88, .32, .37, 1 }),
    }
end

local function SkinState(override)
    local engine = P.SkinPageKit.LoadedEngine()
    local d = engine and engine.DB and engine.DB.characterDetails or {}
    local s = engine and engine.DB and engine.DB.characterStats or {}
    local function Pick(key, source, default)
        if override and override[key] ~= nil then return override[key] end
        if source and source[key] ~= nil then return source[key] end
        return default
    end
    return {
        enabled = Pick("enabled", nil, P.Get("characterPanel", "enabled") ~= false),
        view = Pick("view", d, "modern"),
        detailsEnabled = Pick("detailsEnabled", { detailsEnabled = d.enabled }, true),
        inlineGear = Pick("inlineGear", d, true),
        wideLayout = Pick("wideLayout", d, true),
        showItemLevel = Pick("showItemLevel", d, true),
        showEnchants = Pick("showEnchants", d, true),
        showGems = Pick("showGems", d, true),
        showUpgradeTrack = Pick("showUpgradeTrack", d, true),
        showDurability = Pick("showDurability", d, true),
        statsEnabled = Pick("statsEnabled", { statsEnabled = s.enabled }, true),
        diminishingReturns = Pick("diminishingReturns", s, true),
    }
end

local function SetColor(tex, c, alphaScale)
    tex:SetColorTexture(c[1], c[2], c[3], (c[4] or 1) * (alphaScale or 1))
end

local function SetTextColor(fs, c)
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

local function Box(parent, layer)
    return parent:CreateTexture(nil, layer or "BACKGROUND")
end

local function Text(parent, size, align)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    P.S.SetFont(fs, P.Suite.GlobalFontPath(), size, "")
    fs:SetJustifyH(align or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function NewSlotWidget(parent)
    local slot = CreateFrame("Frame", nil, parent)
    slot.border = Box(slot, "BACKGROUND")
    slot.border:SetAllPoints()
    slot.icon = P.Suite.PrepareIconTexture(Box(slot, "ARTWORK"), true)
    slot.icon:SetPoint("TOPLEFT", 2, -2)
    slot.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    slot.ilvlBg = Box(slot, "OVERLAY")
    slot.ilvlBg:SetSize(24, 11)
    slot.ilvlBg:SetPoint("TOPRIGHT", -1, -1)
    slot.ilvl = Text(slot, 10, "RIGHT")
    slot.ilvl:SetPoint("TOPRIGHT", -2, -1)
    slot.durBg = Box(slot, "OVERLAY")
    slot.durBg:SetSize(24, 10)
    slot.durBg:SetPoint("BOTTOMLEFT", 1, 1)
    slot.dur = Text(slot, 8, "LEFT")
    slot.dur:SetPoint("BOTTOMLEFT", 2, 1)
    slot.card = Box(slot, "BACKGROUND")
    slot.name = Text(slot, 10, "LEFT")
    slot.ench = Text(slot, 9, "LEFT")
    slot.track = Text(slot, 8, "LEFT")
    slot.gems = {}
    for i = 1, 2 do
        local g = Box(slot, "OVERLAY")
        g:SetSize(7, 7)
        slot.gems[i] = g
    end
    return slot
end

local function BuildStatsPane(win, onPart)
    win.statsPane = CreateFrame("Button", nil, win)
    win.statsBg = Box(win.statsPane, "BACKGROUND")
    win.statsBg:SetAllPoints()
    win.statsHeader = Text(win.statsPane, 11, "CENTER")
    win.statsHeader:SetPoint("TOP", 0, -10)
    win.ilvlCard = Box(win.statsPane, "BORDER")
    win.ilvlCard:SetPoint("TOPLEFT", 8, -28)
    win.ilvlCard:SetPoint("TOPRIGHT", -8, -28)
    win.ilvlCard:SetHeight(28)
    win.ilvlText = Text(win.statsPane, 14, "CENTER")
    win.ilvlText:SetPoint("CENTER", win.ilvlCard, "CENTER", 0, 0)
    win.drPill = Text(win.statsPane, 8, "RIGHT")
    win.drPill:SetPoint("TOPRIGHT", -10, -132)
    win.statRows = {}
    for i = 1, 7 do
        win.statRows[i] = {
            label = Text(win.statsPane, 10, "LEFT"),
            val = Text(win.statsPane, 10, "RIGHT"),
            sub = Text(win.statsPane, 8, "LEFT"),
            dr = Text(win.statsPane, 8, "RIGHT"),
        }
    end
    if onPart then win.statsPane:SetScript("OnClick", function() onPart("characterStats") end) end
end

local function BuildWindow(parent, onPart)
    local win = CreateFrame("Frame", nil, parent)
    win.bg = Box(win, "BACKGROUND")
    win.bg:SetAllPoints()
    win.border = CreateFrame("Frame", nil, win, "BackdropTemplate")
    win.border:SetAllPoints()
    win.header = Box(win, "BORDER")
    win.header:SetPoint("TOPLEFT", 1, -1)
    win.header:SetPoint("TOPRIGHT", -1, -1)
    win.header:SetHeight(24)
    win.headerRule = Box(win, "ARTWORK")
    win.headerRule:SetPoint("TOPLEFT", 1, -25)
    win.headerRule:SetPoint("TOPRIGHT", -1, -25)
    win.headerRule:SetHeight(1)
    win.title = Text(win, 12, "CENTER")
    win.title:SetPoint("TOP", 0, -6)
    win.subtitle = Text(win, 10, "CENTER")
    win.subtitle:SetPoint("TOP", 0, -32)
    win.model = Box(win, "BORDER")
    win.portrait = win:CreateTexture(nil, "ARTWORK")
    SetPortraitTexture(win.portrait, "player")
    BuildStatsPane(win, onPart)
    win.gearClick = CreateFrame("Button", nil, win)
    if onPart then win.gearClick:SetScript("OnClick", function() onPart("characterDetails") end) end
    win.slots = {}
    for i = 1, #LEFT_SLOTS + #RIGHT_SLOTS + #WEAPON_SLOTS do win.slots[i] = NewSlotWidget(win) end
    win.tabs = {}
    for i = 1, 3 do win.tabs[i] = { bg = Box(win, "BORDER"), text = Text(win, 10, "CENTER") } end
    return win
end

-- A list row is one line: name, enchant, upgrade step, gems. Offsets from the icon, up to the card's right end.
local LIST_NAME_WIDTH, LIST_ENCH_X, LIST_TRACK_X, LIST_GEMS_X = 164, 174, 246, 290

local function PaintSlotAnnotations(widget, entry, size, side, mode, state, pal)
    local allowOverlay = state.showSlotDetails
    local wide, list = mode == "wide", mode == "list"
    local compact = not wide and not list
    local q = QUALITY[entry[2]]
    -- The list's rows are the view itself; a wide slot's card and name are part of the inline gear.
    local card = list or wide and allowOverlay
    widget.card:SetShown(card)
    if card then
        SetColor(widget.card, pal.card, .92)
        widget.card:ClearAllPoints()
        if list then
            widget.card:SetPoint("TOPLEFT", -2, 2)
            widget.card:SetSize(344, size + 4)
        elseif side == "right" then
            widget.card:SetPoint("TOPRIGHT", 2, 2)
            widget.card:SetSize(188, size + 4)
        else
            widget.card:SetPoint("TOPLEFT", -2, 2)
            widget.card:SetSize(188, size + 4)
        end
    end
    widget.name:SetShown(card and entry[8] ~= nil)
    if widget.name:IsShown() then
        widget.name:ClearAllPoints()
        local rightWide = side == "right" and wide
        widget.name:SetPoint(rightWide and "TOPRIGHT" or "TOPLEFT", rightWide and (-size - 6) or (size + 6), list and -6 or -1)
        widget.name:SetWidth(list and LIST_NAME_WIDTH or 142)
        widget.name:SetJustifyH(rightWide and "RIGHT" or "LEFT")
        widget.name:SetText(Tr(entry[8]))
        if q then widget.name:SetTextColor(q[1], q[2], q[3], 1) else SetTextColor(widget.name, pal.text) end
    end
    local showEnch = allowOverlay and state.showEnchants and entry[5] ~= nil and (not compact or side ~= "weapon")
    widget.ench:SetShown(showEnch)
    if showEnch then
        widget.ench:ClearAllPoints()
        local isMissing = entry[5] == "No ench."
        SetTextColor(widget.ench, isMissing and pal.danger or pal.success)
        widget.ench:SetText(wide and (isMissing and "! " .. Tr("Missing enchant") or Tr("Enchanted")) or Tr(entry[5]))
        local rightSide = side == "right"
        widget.ench:SetPoint(rightSide and "TOPRIGHT" or "TOPLEFT", rightSide and (-size - 5) or (size + (list and LIST_ENCH_X or 5)),
            wide and -14 or list and -7 or -2)
        widget.ench:SetJustifyH(rightSide and "RIGHT" or "LEFT")
    end
    local showTrack = allowOverlay and state.showUpgradeTrack and not P.Suite.Client.isForever
        and entry[6] ~= nil and (not compact or side ~= "weapon")
    widget.track:SetShown(showTrack)
    if showTrack then
        widget.track:ClearAllPoints()
        SetTextColor(widget.track, entry[6] == "MAX" and pal.success or pal.muted)
        widget.track:SetText(entry[6] == "MAX" and Tr("MAX") or entry[6])
        local rightSide = side == "right"
        widget.track:SetPoint(rightSide and "TOPRIGHT" or "TOPLEFT", rightSide and (-size - 5) or (size + (list and LIST_TRACK_X or 5)),
            wide and -25 or list and -7 or -14)
        widget.track:SetJustifyH(rightSide and "RIGHT" or "LEFT")
    end
    local showGems = allowOverlay and state.showGems and (entry[7] or 0) > 0 and (not compact or side ~= "weapon")
    for i = 1, 2 do
        local g = widget.gems[i]
        local on = showGems and i <= (entry[7] or 0)
        g:SetShown(on)
        if on then
            g:ClearAllPoints()
            local rightSide = side == "right"
            -- A wide card holds them behind the upgrade step, on the same line.
            local gx = rightSide and (-size - (wide and 34 or 12) - (i - 1) * 9)
                or (size + (list and LIST_GEMS_X or wide and 34 or 5) + (i - 1) * 9)
            g:SetPoint(rightSide and "TOPRIGHT" or "TOPLEFT", gx, wide and -26 or list and -8 or -24)
            SetColor(g, i == 2 and pal.danger or pal.accent)
        end
    end
end

local function PaintSlot(widget, entry, x, y, size, side, mode, state, pal, isInspect)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", x, -y)
    widget:SetSize(size, size)
    widget:Show()
    local q = QUALITY[entry[2]]
    if q and not state.blizzardOnly then widget.border:SetColorTexture(q[1], q[2], q[3], 1)
    else SetColor(widget.border, pal.border) end
    widget.icon:SetTexture(GetInventoryItemTexture("player", entry[1]) or EMPTY_ICON)
    local allowOverlay = state.showSlotDetails
    local showIlvl = allowOverlay and state.showItemLevel and entry[3] ~= nil
    widget.ilvlBg:SetShown(showIlvl)
    widget.ilvl:SetShown(showIlvl)
    if showIlvl then
        SetColor(widget.ilvlBg, pal.bg, .92)
        widget.ilvl:SetText(tostring(entry[3]))
        if q then widget.ilvl:SetTextColor(q[1], q[2], q[3], 1) else SetTextColor(widget.ilvl, pal.text) end
    end
    local showDur = allowOverlay and state.showDurability and not isInspect and entry[4] ~= nil
    widget.durBg:SetShown(showDur)
    widget.dur:SetShown(showDur)
    if showDur then
        SetColor(widget.durBg, pal.bg, .92)
        widget.dur:SetText(entry[4] .. "%")
        SetTextColor(widget.dur, entry[4] < 75 and pal.warning or pal.success)
    end
    PaintSlotAnnotations(widget, entry, size, side, mode, state, pal)
end

local STAT_DATA = {
    { "Intellect", "594" }, { "Stamina", "3,858" }, { "Armor", "117" },
    { "Critical Strike", "10%", "40 rating", "(0% DR)" },
    { "Haste", "32%", "339 rating", "(0% DR)" },
    { "Mastery", "28%", "127 rating", "(0% DR)" },
    { "Versatility", "21%", "293 rating", "(0% DR)" },
}

local function PaintStats(win, state, pal, x, y, w, h, shown)
    win.statsPane:SetShown(shown)
    if not shown then return end
    win.statsPane:ClearAllPoints()
    win.statsPane:SetPoint("TOPLEFT", x, -y)
    win.statsPane:SetSize(w, h)
    SetColor(win.statsBg, pal.panel)
    SetColor(win.ilvlCard, pal.card)
    win.statsHeader:SetText(Tr("Item Level"))
    SetTextColor(win.statsHeader, pal.title)
    win.ilvlText:SetText("115.69 / 125.94")
    SetTextColor(win.ilvlText, pal.title)
    local showDR = state.enabled and state.statsEnabled and state.diminishingReturns and not P.Suite.Client.isForever
    win.drPill:SetShown(showDR)
    if showDR then
        win.drPill:SetText(Tr("DR"))
        SetTextColor(win.drPill, pal.accent)
    end
    local ry = 72
    for i, item in ipairs(STAT_DATA) do
        local row = win.statRows[i]
        local subOn = showDR and item[3] ~= nil
        -- The DR mark has the line above the first rating.
        if subOn and not STAT_DATA[i - 1][3] then ry = ry + 14 end
        row.label:ClearAllPoints()
        row.label:SetPoint("TOPLEFT", 10, -ry)
        row.label:SetText(Tr(item[1]))
        SetTextColor(row.label, pal.muted)
        row.val:ClearAllPoints()
        row.val:SetPoint("TOPRIGHT", -10, -ry)
        row.val:SetText(item[2])
        SetTextColor(row.val, pal.text)
        row.sub:SetShown(subOn)
        row.dr:SetShown(subOn)
        if subOn then
            row.sub:ClearAllPoints()
            row.sub:SetPoint("TOPLEFT", 10, -(ry + 12))
            row.sub:SetText(Tr(item[3]))
            SetTextColor(row.sub, pal.muted)
            row.dr:ClearAllPoints()
            row.dr:SetPoint("TOPRIGHT", -10, -(ry + 12))
            row.dr:SetText(Tr(item[4]))
            SetTextColor(row.dr, pal.muted)
            ry = ry + 30
        else
            ry = ry + 20
        end
    end
end

local function PaintSlotsAndTabs(win, mode, state, pal, isInspect, w, h)
    local slotSize = mode == "list" and 22 or 32
    local step = mode == "list" and 24 or mode == "wide" and 42 or 37
    local idx = 0
    for i, entry in ipairs(LEFT_SLOTS) do
        idx = idx + 1
        local sx = mode == "list" and 16 or 12
        local sy = mode == "list" and (54 + (idx - 1) * step) or (58 + (i - 1) * step)
        PaintSlot(win.slots[idx], entry, sx, sy, slotSize, "left", mode, state, pal, isInspect)
    end
    for i, entry in ipairs(RIGHT_SLOTS) do
        idx = idx + 1
        local sx = mode == "list" and 16 or mode == "wide" and 536 or 294
        local sy = mode == "list" and (54 + (idx - 1) * step) or (58 + (i - 1) * step)
        if mode == "list" and idx > 15 then win.slots[idx]:Hide()
        else PaintSlot(win.slots[idx], entry, sx, sy, slotSize, mode == "list" and "left" or "right", mode, state, pal, isInspect) end
    end
    for i, entry in ipairs(WEAPON_SLOTS) do
        idx = idx + 1
        if mode == "list" then win.slots[idx]:Hide()
        else
            -- Wide weapons carry a card each, centered under the two columns.
            local baseX, weaponStep = mode == "wide" and 96 or 132, mode == "wide" and 196 or 38
            PaintSlot(win.slots[idx], entry, baseX + (i - 1) * weaponStep, h - 60, slotSize, "weapon", mode, state, pal, isInspect)
        end
    end
    local labels = isInspect and { Tr("Character"), Tr("PvP"), Tr("Guild") } or { Tr("Character"), Tr("Reputation"), Tr("Currency") }
    for i = 1, 3 do
        local tab = win.tabs[i]
        tab.bg:ClearAllPoints()
        tab.bg:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 76, 4)
        tab.bg:SetSize(72, 18)
        SetColor(tab.bg, i == 1 and pal.card or pal.panel)
        tab.text:ClearAllPoints()
        tab.text:SetPoint("CENTER", tab.bg, "CENTER", 0, 0)
        tab.text:SetText(labels[i])
        SetTextColor(tab.text, i == 1 and pal.accent or pal.muted)
    end
end

local function Render(win, state, isInspect, sampleName)
    state.blizzardOnly = not state.enabled
    -- Modern player gear stays active when the shared Classic/Inspect switch is off.
    state.showSlotDetails = state.enabled and state.inlineGear
        and (state.detailsEnabled or (not isInspect and state.view == "modern"))
    local pal = Palette(state.blizzardOnly)
    local retail = not P.Suite.Client.isForever
    local mode = "compact"
    if not isInspect and state.enabled and retail then
        if state.view == "list" then mode = "list"
        elseif state.view == "modern" and state.wideLayout then mode = "wide" end
    end
    local w = isInspect and INSPECT_W or mode == "wide" and WIDE_W or mode == "list" and LIST_W or COMPACT_W
    local h = isInspect and INSPECT_H or mode == "wide" and WIDE_H or mode == "list" and LIST_H or COMPACT_H
    win:SetSize(w, h)
    SetColor(win.bg, pal.bg)
    T.ApplyBackdrop(win.border, { 0, 0, 0, 0 }, pal.border)
    SetColor(win.header, pal.panel)
    SetColor(win.headerRule, pal.accent, .45)
    win.title:SetText(sampleName or Tr("Mapko"))
    SetTextColor(win.title, pal.title)
    win.subtitle:SetText(isInspect and Tr("Level 80 Arcane Mage (Inspect)") or Tr("Level 80 Arcane Mage"))
    SetTextColor(win.subtitle, pal.accent)
    local showModel = mode ~= "list"
    win.model:SetShown(showModel)
    win.portrait:SetShown(showModel)
    if showModel then
        win.model:ClearAllPoints()
        win.model:SetPoint("TOPLEFT", mode == "wide" and 206 or 50, -58)
        win.model:SetSize(mode == "wide" and 164 or 236, mode == "wide" and 320 or 296)
        SetColor(win.model, pal.panel, .85)
        win.portrait:ClearAllPoints()
        win.portrait:SetPoint("CENTER", win.model, "CENTER", 0, 12)
        win.portrait:SetSize(84, 84)
    end
    win.gearClick:ClearAllPoints()
    win.gearClick:SetPoint("TOPLEFT", 6, -54)
    win.gearClick:SetSize(mode == "list" and w - 12 or (mode == "wide" and 560 or 326), h - 86)
    PaintSlotsAndTabs(win, mode, state, pal, isInspect, w, h)
    PaintStats(win, state, pal, mode == "wide" and 576 or 336, 54, mode == "wide" and 176 or 196, h - 66,
        not isInspect and mode ~= "list")
    return w, h
end

function Basic.SetSuiteControlsShown(ui, shown)
    if ui.sharedToolbar then ui.sharedToolbar:SetShown(shown) end
    if ui.fullCanvas then ui.fullCanvas:SetShown(shown) end
    ui.earlier:SetShown(shown)
    ui.later:SetShown(shown)
    ui.readout:SetShown(shown)
    if ui.grips and ui.grips.geo and ui.grips.geo.values then ui.grips.geo.values:SetShown(shown) end
    if not shown then
        for _, button in ipairs(ui.toolbar or {}) do button:Hide() end
        if ui.preview then
            ui.custom:DetachPreview()
            ui.preview:Hide()
        end
    end
end

function Basic.IsBasic(config)
    return config and (config.enabled == false or config.mode == 1)
end

function Basic.Sync(ui, config, width, showEditor, updateHeight, onPart)
    if Basic.IsBasic(config) then
        showEditor(ui, false, width)
        Basic.SetSuiteControlsShown(ui, false)
        updateHeight(ui, Basic.Paint(ui, config, width, onPart))
        return true
    end
    Basic.Hide(ui)
    Basic.SetSuiteControlsShown(ui, true)
    return false
end

function Basic.Paint(ui, config, width, onPart)
    if not ui.basicCanvas then
        ui.basicCanvas = CreateFrame("Frame", nil, ui.host)
        ui.basicCanvas:SetPoint("TOPLEFT", 0, -4)
        ui.basicCanvas:SetPoint("TOPRIGHT", 0, -4)
        ui.basicWindow = BuildWindow(ui.basicCanvas, onPart)
        ui.basicWindow:SetPoint("TOP")
    end
    local state = SkinState()
    state.view = config.previewCharacterView or state.view
    state.enabled = config.enabled ~= false
    local isInspect = ui.mode == "inspect"
    local sample = ui.sample and ui.sample[ui.mode]
    local w, h = Render(ui.basicWindow, state, isInspect, sample and sample.name)
    local scale = math.min(1, math.max(.2, width / w), MAX_HEIGHT / h)
    ui.basicWindow:SetScale(scale)
    ui.basicCanvas:SetHeight(math.ceil(h * scale))
    ui.basicCanvas:Show()
    return math.ceil(h * scale)
end

function Basic.Hide(ui)
    if ui.basicCanvas then ui.basicCanvas:Hide() end
end

function Basic.PaintMini(frame, values)
    local mini = frame.characterBasicMini
    if not mini then
        mini = BuildWindow(frame)
        mini:SetPoint("CENTER")
        mini:EnableMouse(false)
        mini.statsPane:EnableMouse(false)
        mini.gearClick:EnableMouse(false)
        frame.characterBasicMini = mini
    end
    local state = SkinState(values)
    local w, h = Render(mini, state, false)
    local fw, fh = frame:GetWidth() or 0, frame:GetHeight() or 0
    if fw > 0 and fh > 0 then
        mini:SetScale(math.max(.08, math.min((fw - 8) / w, (fh - 8) / h)))
    end
    mini:Show()
end
