local _, P = ...
-- Cooldown manager page: where an entry shows when it is not on a place of
-- its own (moved to another bar, or "Share this place": buffs that take turns
-- on one place of a buff row or buff bar). The words of the Spells list, the
-- small icon on a shared place, and the popover's row, which stores the
-- others' keys in the choice `share` of the buff that owns the place. Which
-- buffs can share, and why another one cannot, is the runtime's rule
-- (Resolve.Places). The owner can borrow the active display of one member.
local Page, CDM, Tr = P.CDMPage, P.Suite.CDM, P.Tr
if not Page then return end
local ID, S = Page.ID, P.S
local Public, SetIcon, ShowTip, HideTip = Page.Public, Page.SetIcon, Page.ShowTip, Page.HideTip
local ButtonText = Page.ButtonText
local floor, max, ceil, format = math.floor, math.max, math.ceil, string.format
local EMPTY = {}

------------------------------------------------------------------ list and preview
-- An entry past Maximum icons that Send excess cooldowns to moves to
-- another bar (runtime rows: movedTo); already translated.
function Page.MovedText(slot)
    return format(Tr("Past Maximum icons: shown on %s."), Page.BarName(slot))
end
-- tile: a list tile or a live bar's entry (runtime rows: movedTo, placeOf, guests).
function Page.PlaceText(tile)
    if tile.movedTo then return Page.MovedText(tile.movedTo) end
    if tile.placeOf then return format(Tr("On the place of %s"), tile.placeOf) end
    if tile.guests then return format(Tr("Shares its place with %s"), tile.guests) end
end
-- A hit covers the whole bar, including the space beyond its icon.
function Page.PaintPlaceBadge(owner, texture, icon, point)
    local badge, side, offset = owner.placeBadge
    if texture then
        local width, height = icon:GetSize()
        if Public(width) and Public(height) then
            side = math.min(width, height)
            offset = (point == "BOTTOMLEFT" or point == "TOPLEFT") and side or 0
        end
        if not side or side <= 0 then texture = nil end
    end
    if not badge then
        if not texture then return end
        badge = { edge = owner:CreateTexture(nil, "OVERLAY", nil, 3),
            icon = P.Suite.PrepareIconTexture(owner:CreateTexture(nil, "OVERLAY", nil, 4), true) }
        badge.edge:SetColorTexture(1, 1, 1, 0.9)
        badge.icon:SetPoint("TOPLEFT", badge.edge, "TOPLEFT", 1, -1)
        badge.icon:SetPoint("BOTTOMRIGHT", badge.edge, "BOTTOMRIGHT", -1, 1)
        owner.placeBadge = badge
    end
    point = point or "BOTTOMRIGHT"
    if texture and badge.side ~= side then
        badge.side = side
        local size = math.min(side, max(10, floor(side * 0.45)))
        badge.edge:SetSize(size, size)
    end
    if texture and (badge.point ~= point or badge.offset ~= offset) then
        badge.point, badge.offset = point, offset
        badge.edge:ClearAllPoints()
        badge.edge:SetPoint("BOTTOMRIGHT", icon, point, offset, point == "TOPLEFT" and -offset or 0)
    end
    if badge.texture == texture then return end
    badge.texture = texture
    if texture then SetIcon(badge.icon, texture) end
    badge.edge:SetShown(texture ~= nil)
    badge.icon:SetShown(texture ~= nil)
end

------------------------------------------------------------------ popover row
-- The places of the popover's bar under the scope it edits, read again only
-- when something they depend on moved (a slider tick repaints the popover).
local places = {}
local function Places()
    local read, slot = S.CooldownManagerPlaces, Page.selected
    if not read or Page.ForeignSpec() then return nil end
    local generation = S.CooldownManagerGeneration
    local gen, scope, kind = generation and generation() or 0, Page.spellSpecScope == true, Page.Kind(slot)
    local spells, lists, spec = Page.SpellOverrides(), P.Get(ID, "listsData"), Page.Spec()
    if places.slot == slot and places.gen == gen and places.scope == scope and places.kind == kind and places.spells == spells
        and places.lists == lists and places.spec == spec then return places end
    places.slot, places.gen, places.scope, places.kind = slot, gen, scope, kind
    places.spells, places.lists, places.spec = spells, lists, spec
    local choices, rows, byKey = {}, Page.Entries(slot) or EMPTY, {}
    for i = 1, #rows do
        local key = Page.EntryKey(rows[i])
        if key then choices[key], byKey[key] = Page.SpellFields(key), rows[i] end
    end
    places.rows, places.byKey = rows, byKey
    places.hosts, places.kinds, places.refused, places.away = read(slot, choices)
    return places
end
-- The buffs on the place that shows `key`, its owner first, then in bar order.
local function Group(key)
    local hosts, owner = places.hosts, places.hosts[key] or key
    local group = { owner }
    for i = 1, #places.rows do
        local other = places.rows[i].key
        if other ~= owner and hosts[other] == owner then group[#group + 1] = other end
    end
    return group
end
-- Why `other` cannot share the place that shows `key`: a header of the + menu
-- and what to do about it. Nil when it fits, false for what is no buff.
local ONE_UNIT = "A place shows one kind only: for example buffs on you, or debuffs on your target."
local REASONS = {
    ["player+"] = { "Can't share: buff on you", ONE_UNIT },
    ["player-"] = { "Can't share: debuff on you", ONE_UNIT },
    ["target+"] = { "Can't share: buff on your target", ONE_UNIT },
    ["target-"] = { "Can't share: debuff on your target", ONE_UNIT },
    group = { "Can't share: group buff", "It is tracked on your whole group." },
    both = { "Can't share: on you and your target", "Set its Track on to Me or Target first." },
    timer = { "Can't share: own timer", "Its custom timer needs a place of its own." },
    sound = { "Can't share: sound needs its own place", "Choose another sound for it first." },
}
local function Reason(key, other)
    local kind = places.kinds[other]
    if kind == places.kinds[key] then return nil end
    return REASONS[kind or places.refused[other]] or false
end
-- Whether the row shows: the buff can share, and the bar has another buff. One
-- that does not fit is in the + menu too, with the reason.
function Page.CanShare(key)
    if not (Places() and places.kinds[key]) then return false end
    for i = 1, #places.rows do
        local other = places.rows[i].key
        if other ~= key and Reason(key, other) ~= false then return true end
    end
    return false
end
-- The configured place, even while the owner's talents keep it off the bar.
function Page.SharedPlace(key)
    if Places() then return places.hosts[key] end
end
local function StyleKey(owner)
    return CDM.PlaceStyleKey(owner, Page.SpellFields(owner), places.hosts, places.away)
end
local function MasterKey(owner)
    local key = (Page.SpellFields(owner) or EMPTY).shareMaster
    if key and places.hosts[key] == owner and not places.away[key] and not places.away[owner] then return key end
    return ""
end
function Page.PlaceOwner(key)
    local owner = Page.SharedPlace(key)
    if not owner or places.away[owner] then return end
    local style, partner, master = StyleKey(owner)
    if partner and key == partner then return owner, key, owner end
    local countdownSource = master == key and style or nil
    if owner ~= key then return owner, style, nil, countdownSource end
    if partner then return nil, key, partner end
    if style ~= owner then return nil, style, nil, countdownSource end
end
-- With no explicit master choice, use the shared countdown before the bar default.
function Page.PlaceCountdown(default)
    local source = Page.popover.countdownSource
    if source then
        local choice = Page.SpellField(source, "timeText")
        if choice == CDM.CHOICE.YES or choice == CDM.CHOICE.NO then return choice == CDM.CHOICE.YES end
    end
    return default
end
-- What an entry's own look dresses on the action bars, also on another one's
-- place: its glow and its countdown there (ActionGlows.lua).
local AURA, AURA_GLOW = CDM.ACTION_AURA, CDM.ACTION_AURA_GLOW
local ACTION_BARS = { glowStyle = "glow", glowColor = "glow", stackGlow = "glow", threshold = "time", tenthsSeconds = "time" }
function Page.OnActionBars(key, fields)
    local part, shown = ACTION_BARS[key], fields and fields.actionAuraDisplay
    if not (part and fields and fields.actionGlowSpell) then return false end
    if part == "glow" then return fields.actionAuraGlow ~= AURA_GLOW.HIDE end
    return shown == AURA.FULL or shown == AURA.TIME
end
-- The source edits the active look. The owner still edits tracking and missing states.
function Page.SetByOwner(field, fields)
    local pop = Page.popover
    if not pop.placeStyle or field.key == "share" or field.kind == "placeChoice" or field.section.onPlace then return false end
    -- The priority button has its own countdown even with a shared look.
    if field.key == "timeText" and pop.countdownSource then return false end
    if Page.OnActionBars(field.key, fields) then return false end
    if CDM.PLACE_STYLE_FIELDS[field.key] then return pop.key ~= pop.placeStyle end
    return pop.placeOwner ~= nil
end

-- The followers a buff names: the ones on its place, and names that have no
-- effect now: another specialization's buffs, ones that do not fit at the
-- moment and ones on another buff's place.
local function Stored(key)
    local list, fields = {}, Page.SpellFields(key)
    for name in (fields and fields.share or ""):gmatch("%S+") do list[#list + 1] = name end
    return list
end
-- edits[owner]: its new list. Takes `key` off every list of the bar that names it.
local function Free(key, edits)
    for i = 1, #places.rows do
        local owner = places.rows[i].key
        local list = edits[owner] or Stored(owner)
        for j = #list, 1, -1 do
            if list[j] == key then
                table.remove(list, j)
                edits[owner] = list
            end
        end
    end
end
-- Names of `key` that go on without a place on this bar: a buff that joins or
-- leaves a place must not claim others by an old choice.
local function Absent(key)
    local list = {}
    for _, name in ipairs(Stored(key)) do if not places.byKey[name] then list[#list + 1] = name end end
    return list
end
-- One history entry for every place a change touches, in the edited scope.
-- Nobody clears the choice, or is stored where a clear would bring a shared one back.
local function Store(edits)
    if P.Combat() then return Page.Fail("Finish combat before editing the suite") end
    local spells, lists = Page.EditSpells()
    local map = Page.SpellEditMap(spells, true)
    if not map then return Page.Fail("Your specialization is not known yet.") end
    for owner, list in pairs(edits) do
        local text = table.concat(list, " ")
        if text == "" and not Page.StoresOff(owner, "share") then text = nil end
        local fields = map[owner] or {}
        local current = Page.SpellFields(owner) or EMPTY
        local members = " " .. (text or "") .. " "
        for _, field in ipairs({ "shareStyle", "shareMaster" }) do
            local member = current[field]
            if member and member ~= "" and (#list == 0 or member ~= owner and not members:find(" " .. member .. " ", 1, true)) then
                fields[field] = Page.StoresOff(owner, field) and "" or nil
            end
        end
        fields.share = text
        map[owner] = next(fields) and fields or nil
    end
    local count = 0
    for _ in pairs(map) do count = count + 1 end
    if count > CDM.LIMITS.spells then return Page.Fail("Too many spell choices.") end
    local ok, reason = Page.Commit("Share this place", lists, spells)
    if not ok then Page.Fail(reason) end
end
-- `other` moves to the place that shows `key` and brings the buffs on its own.
local function Join(key, other)
    local hosts, edits, list, seen = places.hosts, {}, {}, {}
    local owner, moved = hosts[key] or key, Group(other)
    if moved[1] ~= other then moved = { other } end
    local function Add(name)
        if seen[name] or name == owner then return end
        seen[name], list[#list + 1] = true, name
    end
    for _, name in ipairs(Stored(owner)) do if not hosts[name] or hosts[name] == owner then Add(name) end end
    for _, name in ipairs(moved) do Add(name) end
    for _, name in ipairs(moved) do
        for _, absent in ipairs(Absent(name)) do Add(absent) end
        Free(name, edits)
    end
    for _, name in ipairs(moved) do if edits[name] or #Stored(name) > 0 then edits[name] = {} end end
    if #list > CDM.SHARE_MAX then return Page.Fail(format(Tr("At most %d buffs share one place."), CDM.SHARE_MAX + 1)) end
    edits[owner] = list
    Store(edits)
end
local function Leave(key)
    local edits, rest = {}, Absent(key)
    Free(key, edits)
    if #rest < #Stored(key) then edits[key] = rest end
    Store(edits)
end
local function OpenMenu(self)
    local key = Page.popover.key
    if P.Combat() or not Places() then return end
    local items, owner, refused, order = {}, places.hosts[key] or key, {}, {}
    for i = 1, #places.rows do
        local row = places.rows[i]
        local other = row.key
        local reason = Reason(key, other)
        if reason ~= false and other ~= key and (places.hosts[other] or other) ~= owner then
            local list = items
            if reason then
                list = refused[reason]
                if not list then
                    list = {}
                    refused[reason], order[#order + 1] = list, reason
                end
            end
            list[#list + 1] = { value = other, text = Page.Plain(row.name) or other, translate = false, icon = row.texture,
                disabled = reason ~= nil, tooltip = reason and Tr(reason[2]) or nil }
        end
    end
    -- The buffs that do not fit come last, under the reason.
    for _, reason in ipairs(order) do
        items[#items + 1] = { header = true, dividerBefore = #items > 0, text = Tr(reason[1]), translate = false }
        for _, item in ipairs(refused[reason]) do items[#items + 1] = item end
    end
    Page.dropdownOpen = true
    P.W.OpenDropdown(self, items, nil, function(other)
        if Page.popover:IsShown() and Page.popover.key == key and Places() then Join(key, other) end
    end)
end
local function TileClick(self)
    if self.key and self.index > 1 and Places() then Leave(self.key) end
end
local function TileEnter(self)
    local entry = places.byKey[self.key]
    ShowTip(self, entry and Page.Plain(entry.name) or self.key,
        Tr(self.index > 1 and "Click: it gets its own place back." or "This buff sets the position."))
end
-- To the buff whose look the place has: its row in the Spells list, or this
-- popover where the list does not show it.
local function EditStyle()
    local owner = Page.SharedPlace(Page.popover.key)
    local key, grid = Page.popover.stylePartner or owner and StyleKey(owner), Page.ui and Page.ui.grid
    local entry, tile = key and places.byKey[key], grid and grid:Tile(key)
    if not entry or P.Combat() or not Page.FlushPopoverInputs() then return end
    if tile and tile:IsVisible() then
        Page.pendingSpellEntry = { slot = Page.selected, key = key }
        Page.RevealPendingSpellEntry()
        return
    end
    Page.TogglePopover({ key = key, name = entry.name, texture = entry.texture, family = Page.Family(Page.selected),
        aura = entry.aura, unit = entry.unit, auraHelpful = entry.auraHelpful }, Page.popover.anchor)
end
local function OwnPlace()
    if Places() then Leave(Page.popover.key) end
end
local function MenuEnter(self)
    ShowTip(self, Tr("Add a buff"), Tr("It shows here instead of on a place of its own."))
end

local ICON, ARROW, GAP, SMALL = 24, 16, 2, 18
-- The first icon owns the position, even when it borrows another look.
local function GoldEdge(owner, icon)
    local edge, color = owner:CreateTexture(nil, "BACKGROUND"), P.T.colors.warning
    edge:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
    edge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
    edge:SetColorTexture(color and color[1] or 0.85, color and color[2] or 0.64, color and color[3] or 0.26, 1)
    return edge
end
-- Every tile at once: the popover forwards the wheel of what a row holds then.
function Page.ShareControls(row, x)
    row.tiles = {}
    for i = 1, CDM.SHARE_MAX + 1 do
        local tile = CreateFrame("Button", nil, row)
        tile:SetSize(ICON, ICON)
        tile:SetPoint("LEFT", row, "LEFT", x + (i > 1 and ARROW or 0) + (i - 1) * (ICON + GAP), 0)
        tile.icon = P.Suite.PrepareIconTexture(tile:CreateTexture(nil, "ARTWORK"), true)
        tile.icon:SetAllPoints(tile)
        tile.index = i
        tile:SetScript("OnClick", TileClick)
        tile:SetScript("OnEnter", TileEnter)
        tile:SetScript("OnLeave", HideTip)
        row.tiles[i] = tile
    end
    row.gold = GoldEdge(row.tiles[1], row.tiles[1].icon)
    row.arrow = P.ArrowIcon(row, "right", 10)
    row.arrow:ClearAllPoints()
    row.arrow:SetPoint("CENTER", row, "LEFT", x + ICON + (ARROW + GAP) / 2, 0)
    row.add = Page.Button(row, "+", ICON, ICON, OpenMenu)
    row.add._msuf2DropdownPreferredWidth = 250 -- the reasons in one line
    row.add:HookScript("OnEnter", MenuEnter)
    row.add:HookScript("OnLeave", HideTip)
    row.note = Page.Label(row, "GameFontDisableSmall", "", "muted")
    row.note:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
    row.note:SetWidth(row:GetWidth())
    row.note:SetWordWrap(true)
end

local function SetChoice(owner, field, value)
    local ok, reason = Page.SetSpellField(owner, field, value)
    if not ok then Page.Fail(reason) end
end
function Page.ResetPlaceChoice(field)
    local owner = Page.SharedPlace(Page.popover.key)
    if owner then SetChoice(owner, field, nil) end
end
local function OpenChoice(self)
    local pop = Page.popover
    if P.Combat() or not Page.FlushPopoverInputs() then return end
    local key, slot, scope, spec = pop.key, Page.selected, Page.spellSpecScope, Page.Spec()
    local owner = Page.SharedPlace(key)
    if not owner or places.away[owner] then return end
    local items, field = {}, self.placeField
    local master = field == "shareMaster"
    if not master and pop.stylePartner then return end
    if master then items[1] = { value = "", text = Tr("Expires first"), translate = false } end
    for _, member in ipairs(Group(owner)) do
        local entry = places.byKey[member]
        items[#items + 1] = { value = member, text = Page.Plain(entry.name) or member, translate = false,
            icon = entry.texture, disabled = places.away[member] == true }
    end
    Page.dropdownOpen = true
    P.W.OpenDropdown(self, items, master and MasterKey(owner) or StyleKey(owner), function(member)
        if P.Combat() or not pop:IsShown() or pop.key ~= key or slot ~= Page.selected or scope ~= Page.spellSpecScope
            or spec ~= Page.Spec() or Page.SharedPlace(key) ~= owner or places.away[owner] then return end
        if not master and pop.stylePartner then return end
        if not (master and member == "") and (places.hosts[member] ~= owner or places.away[member]) then return end
        if member == (master and "" or owner) then member = Page.StoresOff(owner, field) and "" or nil end
        SetChoice(owner, field, member)
    end)
end
function Page.PlaceChoiceControls(row, x)
    local choice = Page.Chevron(Page.Button(row, "", 150, 22, OpenChoice))
    choice.placeField = row.field.key
    choice:SetPoint("LEFT", row, "LEFT", x, 0)
    choice.icon = P.Suite.PrepareIconTexture(choice:CreateTexture(nil, "ARTWORK"), true)
    choice.icon:SetSize(SMALL, SMALL)
    choice.icon:SetPoint("LEFT", choice, "LEFT", 3, 0)
    local label = P.HM.GetControlLabel(choice)
    if label then
        label:ClearAllPoints()
        label:SetPoint("LEFT", choice.icon, "RIGHT", 4, 0)
        label:SetPoint("RIGHT", choice.chevron, "LEFT", -2, 0)
        label:SetJustifyH("LEFT")
    end
    row.choice = choice
    if choice.placeField == "shareMaster" then return end
    row.active = Page.Label(row, "GameFontHighlightSmall", Tr("Active buff"))
    row.active:SetPoint("LEFT", row, "LEFT", x, 0)
    local look, width = CreateFrame("Frame", nil, row), row:GetWidth()
    look:SetWidth(width)
    look:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
    look.text = Page.Label(look, "GameFontDisableSmall", "", "muted")
    look.text:SetPoint("TOPLEFT", look, "TOPLEFT", 0, 0)
    look.text:SetWidth(width)
    look.text:SetWordWrap(true)
    look.edit = Page.Button(look, "", (width - 8) / 2, 24, EditStyle)
    look.edit:SetPoint("BOTTOMLEFT", look, "BOTTOMLEFT", 0, 6)
    look.own = Page.Button(look, "Own place again", (width - 8) / 2, 24, OwnPlace)
    look.own:SetPoint("BOTTOMRIGHT", look, "BOTTOMRIGHT", 0, 6)
    for _, button in ipairs({ look.edit, look.own }) do
        Page.FitSpellCaption(button)
        Page.ForwardWheel(button, Page.popover.scroll)
    end
    row.look = look
end
function Page.PaintPlaceChoice(row)
    local key, look = Page.popover.key, row.look
    local owner = places.hosts[key]
    local partner = look and Page.popover.stylePartner
    local source, own = partner or look and StyleKey(owner) or MasterKey(owner), Page.OwnSpellFields(owner)
    local entry = places.byKey[source]
    local name = entry and (Page.Plain(entry.name) or source) or Tr("Expires first")
    Page.SetRaw(row.label, Tr(row.field.label))
    row.reset:SetShown(not partner and own ~= nil and own[row.field.key] ~= nil)
    row.choice:SetShown(not partner)
    if row.active then row.active:SetShown(partner ~= nil) end
    row.choice:SetEnabled(not places.away[owner])
    ButtonText(row.choice, name)
    row.choice.icon:SetShown(entry ~= nil)
    if entry then SetIcon(row.choice.icon, entry.texture) end
    if not look then
        row.placeHelp = Page.popover.rows.share.placeHelp
        return
    end
    local help = partner and Tr("Each buff uses its own style when it appears here.")
        or format(Tr(places.away[owner] and "%s is off with your current talents. Until it is back, each buff has its own place and look."
            or "All buffs use the glow, text and borders of %s, even when it’s inactive."), name)
    row.placeHelp = help
    Page.SetRaw(look.text, help)
    look.edit:SetShown(source ~= key)
    look.own:SetShown(owner ~= key)
    if source ~= key then ButtonText(look.edit, format(Tr("Edit %s"), name)) end
    row.noteHeight = ceil(look.text:GetStringHeight() or 12) + ((source ~= key or owner ~= key) and 36 or 4)
    look:SetHeight(row.noteHeight)
end
-- The place that shows the popover's buff; + while the bar has another buff.
function Page.PaintShare(row)
    if not Places() then return end
    local key, others = Page.popover.key, 0
    local group = Group(key)
    for i = 1, #places.rows do if Reason(key, places.rows[i].key) ~= false then others = others + 1 end end
    for i, tile in ipairs(row.tiles) do
        local entry = group[i] and places.byKey[group[i]]
        tile.key = entry and group[i] or nil
        tile:SetShown(entry ~= nil)
        if entry then SetIcon(tile.icon, entry.texture) end
    end
    row.add:SetShown(#group <= CDM.SHARE_MAX and others > #group)
    row.add:ClearAllPoints()
    row.add:SetPoint("LEFT", #group > 1 and row.tiles[#group] or row.tiles[1], "RIGHT", #group > 1 and GAP or ARROW + GAP, 0)
    -- A buff on another one's place reads where its look is set instead.
    local own = group[1] == key
    local master = #group > 1 and MasterKey(group[1])
    local entry = places.byKey[master]
    row.placeHelp = entry and format(Tr("While %s is active, it takes priority. When it ends, the next active buff takes its place."),
        Page.Plain(entry.name) or master) or Tr(row.field.help)
    Page.SetRaw(row.note, own and row.placeHelp or "")
    row.noteHeight = own and ceil(row.note:GetStringHeight() or 12) + 2 or 0
    row.gold:SetShown(#group > 1)
end
