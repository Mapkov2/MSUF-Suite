-- A home with a long title forces the count onto the subtitle in the old layout.
local menu = assert(arg[1]) .. "/MSUF_Suite_Options/Menu/"
local P = { Suite = {}, SetTranslatedText = function(font, text) font.text = text end }
assert(loadfile(menu .. "ElementList.lua"))("Options", P)
assert(loadfile(menu .. "ElementListLayout.lua"))("Options", P)
assert(loadfile(menu .. "EditorHomesList.lua"))("Options", P)
local function Noop() end
local function Region(text)
    return { text = text, IsShown = function() return true end, SetPoint = Noop, ClearAllPoints = Noop,
        SetJustifyV = Noop, SetHeight = Noop, SetWordWrap = function(self, value) self.wrap = value end, SetWidth = function(self, width) self.width = width end,
        GetText = function(self) return self.text end, GetStringHeight = function() return 14 end,
        GetUnboundedStringWidth = function(self) return #self.text * 6 end }
end
local row = Region()
row.labelLeft, row.labelInset, row.baseHeight = 13, 21, 38
row.label, row.subText = "Borders and shadows", "Backdrop, outer frame, glow"
row.text, row.status, row.sub = Region(row.label), Region("2 on"), Region(row.subText)
P.ElementList.Place(row, {}, 0, 152)
assert(not row.sub.wrap and row.labelInset + row.text.width + 4 + row.status.width <= 152 and row.labelInset + row.sub.width <= 152, "count overlaps subtitle")
assert(row.sub.text == "Backdrop, outer fr..." and row.sub:GetUnboundedStringWidth() <= row.sub.width,
    "subtitle does not end with a fitting ellipsis")
row.subText = "12345678901234567\195\164 more words"
P.ElementList.Place(row, {}, 0, 151)
assert(row.sub.text == "12345678901234567...", "subtitle split a UTF-8 character")
P.ElementList.Place(row, {}, 0, 440)
assert(row.sub.wrap and row.sub.text == row.subText, "wide row lost its full subtitle")
row.status.text = "One bag, reagent bag and keyring"
row.status.SetPoint = function(self, _, _, _, _, y) self.y = y end
P.ElementList.Place(row, {}, 0, 152)
assert(row.text.width >= row.text:GetUnboundedStringWidth() and row.sub.width == row.text.width
    and row.status.y <= -3 - 17 - 14 and row._placeH >= -row.status.y + 17, "long status erased the home title")
