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

-- Heading has already translated the key. Only English menus need the long section name.
local function CheckSection(client, host, key, translated, expected, globalLocale, lateHost)
    local function Frame()
        return { CreateTexture = Frame, SetPoint = Noop, ClearAllPoints = Noop, SetHeight = Noop,
            SetJustifyH = Noop, SetWordWrap = Noop, SetMaxLines = Noop, SetNonSpaceWrap = Noop,
            EnableMouse = Noop, SetColorTexture = Noop, SetTextColor = Noop, SetScript = Noop,
            HookScript = Noop, SetShown = Noop }
    end
    local scope = setmetatable({ MSUF = globalLocale and { LOCALE = globalLocale }, CreateFrame = Frame, GetTime = function() return 1 end,
        GetLocale = function() return client end }, { __index = _G })
    scope._G, scope.MSUF_NS = scope, host
    local suite = {}
    local bridge = assert(loadfile(arg[1] .. "/MSUF_Suite/Core/HostBridge.lua", "t", scope))
    if setfenv then setfenv(bridge, scope) end
    bridge("MSUF_Suite", suite)
    local white = { 1, 1, 1 }
    local theme = { colors = { accent = white, text = white, muted = white }, ApplyMenuFont = Noop,
        controlHeights = { switchList = 16, buttonMini = 20 }, EditorRole = Noop }
    function theme.Font(_, _, text)
        local font = Frame()
        font.text = text == key and translated or text
        return font
    end
    local options = { M = {}, T = theme, SetTranslatedText = P.SetTranslatedText,
        Suite = suite,
        BasicsPanel = { Surface = Noop, AttachScroll = function(panel) panel.clip, panel.content = Frame(), Frame() end } }
    for _, name in ipairs({ "ElementList.lua", "ElementListOptions.lua" }) do
        local chunk = assert(loadfile(menu .. name, "t", scope))
        if setfenv then setfenv(chunk, scope) end
        chunk("Options", options)
    end
    local model = { OPTIONS = { dimOff = true }, LIST = {}, GROUPS = {
        { id = "section", title = key, section = true }, { id = "ordinary", title = key } } }
    local function CheckHeadings(wanted)
        local headers = options.ElementList.Build(Frame(), {}, model, {}).headers
        assert(headers.ordinary.title.text == translated, "ordinary heading lost its translation")
        assert(headers.section.title.text == wanted, client .. " section showed " .. headers.section.title.text .. " instead of " .. wanted)
    end
    CheckHeadings(expected)
    if lateHost then
        scope.MSUF_NS = lateHost
        CheckHeadings(translated)
        scope.MSUF_NS = nil
        CheckHeadings(translated)
    end
end
local german = { GetEffectiveLocale = function() return "deDE" end, PendingLocale = "enUS" }
CheckSection("enUS", german, "Bars", "Balken", "Balken")
CheckSection("enGB", german, "Auras", "Auren", "Auren")
CheckSection("frFR", german, "Appearance", "Aussehen", "Aussehen")
CheckSection("deDE", { LOCALE = "deDE" }, "Alerts", "Hinweise", "Hinweise")
CheckSection("enUS", { LOCALE = "deDE" }, "Bars", "Balken", "Balken")
CheckSection("deDE", { GetEffectiveLocale = function() return "enUS" end }, "Indicators", "Icons", "Indicators")
CheckSection("frFR", { LOCALE = "enGB" }, "Indicators", "Icons", "Indicators")
CheckSection("enGB", nil, "Indicators", "Icons", "Indicators")
CheckSection("deDE", {}, "Bars", "Balken", "Balken")

-- A legacy host may still report its language when the bridge is not ready.
CheckSection("enUS", nil, "Bars", "Balken", "Balken", "deDE")
CheckSection("deDE", {}, "Indicators", "Icons", "Indicators", "enUS")
CheckSection("enUS", german, "Bars", "Balken", "Balken", "enUS")

-- The active value wins over an older field. An absent bridge result must not poison the cache.
CheckSection("enUS", { LOCALE = "deDE", GetEffectiveLocale = function() return nil end }, "Bars", "Balken", "Balken")
local reads = 0
local late = { LOCALE = "enUS", GetEffectiveLocale = function() reads = reads + 1 return "deDE" end }
CheckSection("enUS", nil, "Bars", "Balken", "Bars", "enUS", late)
assert(reads == 1, "late host language was missed or read repeatedly")
