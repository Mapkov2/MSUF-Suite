local _, P = ...
-- Cooldown manager page: where an entry shows when it is not on a place of
-- its own (moved to another bar, or "Share this place": buffs that take turns
-- on one place of a buff row or buff bar). The words of the Spells list, the
-- small icon on a shared place, and the popover's row, which stores the
-- others' keys in the choice `share` of the buff that owns the place. Which
-- buffs can share is the runtime's rule (Resolve.Places).
local Page, CDM, Tr = P.CDMPage, P.Suite.CDM, P.Tr
if not Page then return end
local ID, S = Page.ID, P.S
local Public, SetIcon, ShowTip, HideTip = Page.Public, Page.SetIcon, Page.ShowTip, Page.HideTip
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
-- The first other buff of a shared place, as a small icon in the lower right
-- corner of `icon` (a buff bar's icon is the square at its left end).
function Page.PaintPlaceBadge(owner, texture, icon)
    local badge = owner.placeBadge
    if not badge then
        if not texture then return end
        badge = { edge = owner:CreateTexture(nil, "OVERLAY", nil, 3),
            icon = P.Suite.PrepareIconTexture(owner:CreateTexture(nil, "OVERLAY", nil, 4), true) }
        badge.edge:SetColorTexture(1, 1, 1, 0.9)
        badge.icon:SetPoint("TOPLEFT", badge.edge, "TOPLEFT", 1, -1)
        badge.icon:SetPoint("BOTTOMRIGHT", badge.edge, "BOTTOMRIGHT", -1, 1)
        owner.placeBadge = badge
    end
    local height = texture and icon:GetHeight()
    height = Public(height) and type(height) == "number" and height or 0
    if texture and badge.height ~= height then
        badge.height = height
        badge.edge:SetSize(max(10, floor(height * 0.45)), max(10, floor(height * 0.45)))
        badge.edge:ClearAllPoints()
        badge.edge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMLEFT", height, 0)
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
    places.hosts, places.kinds = read(slot, choices)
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
-- Whether the row shows: the buff can share, and the bar has another that fits.
function Page.CanShare(key)
    local kinds = Places() and places.kinds
    if not (kinds and kinds[key]) then return false end
    for other, kind in pairs(kinds) do
        if other ~= key and kind == kinds[key] then return true end
    end
    return false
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
    local spells = CDM.Codec.DecodeSpells(P.Get(ID, "spellsData"))
    local map = Page.SpellEditMap(spells, true)
    if not map then return Page.Fail("Your specialization is not known yet.") end
    for owner, list in pairs(edits) do
        local text = table.concat(list, " ")
        if text == "" and not Page.StoresOff(owner, "share") then text = nil end
        local fields = map[owner] or {}
        fields.share = text
        map[owner] = next(fields) and fields or nil
    end
    local count = 0
    for _ in pairs(map) do count = count + 1 end
    if count > CDM.LIMITS.spells then return Page.Fail("Too many spell choices.") end
    local ok, reason = Page.Commit("Share this place", nil, spells)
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
    if P.Combat() or not P.W.OpenDropdown or not Places() then return end
    local items, kinds, owner = {}, places.kinds, places.hosts[key] or key
    for i = 1, #places.rows do
        local row = places.rows[i]
        local other = row.key
        if other ~= key and kinds[other] and kinds[other] == kinds[key] and (places.hosts[other] or other) ~= owner then
            items[#items + 1] = { value = other, text = Page.Plain(row.name) or other, translate = false, icon = row.texture }
        end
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
        Tr(self.index > 1 and "Click: it gets its own place back." or "The place, its glow and its text settings are this buff's."))
end
local function MenuEnter(self)
    ShowTip(self, Tr("Add a buff"), Tr("It shows here instead of on a place of its own."))
end

local ICON, ARROW, GAP = 24, 16, 2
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
    row.arrow = P.ArrowIcon(row, "right", 10)
    row.arrow:ClearAllPoints()
    row.arrow:SetPoint("CENTER", row, "LEFT", x + ICON + (ARROW + GAP) / 2, 0)
    row.add = Page.Button(row, "+", ICON, ICON, OpenMenu)
    row.add:HookScript("OnEnter", MenuEnter)
    row.add:HookScript("OnLeave", HideTip)
    row.note = Page.Label(row, "GameFontDisableSmall", "", "muted")
    row.note:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
    row.note:SetWidth(row:GetWidth())
    row.note:SetWordWrap(true)
end
-- The place that shows the popover's buff; + while another buff of the bar fits.
function Page.PaintShare(row)
    if not Places() then return end
    local key, fitting = Page.popover.key, 0
    local group = Group(key)
    for _, kind in pairs(places.kinds) do if kind == places.kinds[key] then fitting = fitting + 1 end end
    for i, tile in ipairs(row.tiles) do
        local entry = group[i] and places.byKey[group[i]]
        tile.key = entry and group[i] or nil
        tile:SetShown(entry ~= nil)
        if entry then SetIcon(tile.icon, entry.texture) end
    end
    row.add:SetShown(#group <= CDM.SHARE_MAX and fitting > #group)
    row.add:ClearAllPoints()
    row.add:SetPoint("LEFT", #group > 1 and row.tiles[#group] or row.tiles[1], "RIGHT", #group > 1 and GAP or ARROW + GAP, 0)
    local note, owner = Tr(row.field.help), group[1] ~= key and places.byKey[group[1]]
    if owner then note = note .. " " .. format(Tr("Look and text come from %s."), Page.Plain(owner.name) or group[1]) end
    Page.SetRaw(row.note, note)
    row.noteHeight = ceil(row.note:GetStringHeight() or 12) + 2
end
