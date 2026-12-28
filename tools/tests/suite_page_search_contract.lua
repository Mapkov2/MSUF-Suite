-- PageSearch popup panels use ElementList.BuildClip/BuildSearch without being parts lists.
-- On Show, Menu2's styled ScrollFrame calls child:GetHeight() from OnShow, which resolves the
-- clip rect and synchronously fires OnSizeChanged on panel.clip (MSUF_Menu2_Theme_Scroll.lua:160).
local root = assert(arg[1])
local menu = root .. "/MSUF_Suite_Options/Menu/"

local function Noop() end
local layoutCalls, lastLayoutWidth = 0, nil

local function NewFontString(parent)
    return {
        parent = parent, text = "", width = 0, height = 14, color = { 1, 1, 1, 1 },
        SetPoint = Noop, ClearAllPoints = Noop, SetJustifyH = Noop, SetJustifyV = Noop,
        SetWordWrap = Noop, SetNonSpaceWrap = Noop, SetMaxLines = Noop, SetSpacing = Noop,
        SetWidth = function(self, w) self.width = w end,
        GetWidth = function(self) return self.width end,
        SetHeight = function(self, h) self.height = h end,
        GetHeight = function(self) return self.height end,
        GetStringHeight = function(self) return self.height end,
        GetUnboundedStringWidth = function(self) return #self.text * 6 end,
        GetStringWidth = function(self) return #self.text * 6 end,
        SetText = function(self, text) self.text = tostring(text or "") end,
        GetText = function(self) return self.text end,
        SetTextColor = function(self, r, g, b, a) self.color = { r, g, b, a or 1 } end,
        SetAlpha = Noop, Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on == true end,
        IsShown = function(self) return self.shown ~= false end,
        GetFont = function() return "STANDARD", 12, "" end,
    }
end

local function NewTexture(parent)
    return {
        parent = parent, shown = true,
        SetAllPoints = Noop, SetPoint = Noop, ClearAllPoints = Noop,
        SetSize = Noop, SetWidth = Noop, SetHeight = Noop,
        SetColorTexture = Noop, SetTexture = Noop, SetVertexColor = Noop,
        SetShown = function(self, on) self.shown = on == true end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end,
    }
end

local function Fire(frame, script, ...)
    local fn = frame.scripts and frame.scripts[script]
    if fn then fn(frame, ...) end
end

local function IsVisible(frame)
    local cur = frame
    while cur do
        if cur.shown == false then return false end
        cur = cur.parent
    end
    return true
end

local function NewFrame(kind, _, parent)
    local frame = {
        kind = kind, parent = parent, children = {}, scripts = {}, events = {},
        shown = true, width = 0, height = 0, level = 1, strata = "MEDIUM",
        text = "", scroll = 0, pendingSize = false,
    }
    if parent then parent.children[#parent.children + 1] = frame end
    function frame:SetSize(w, h)
        local changed = self.width ~= w or self.height ~= h
        self.width, self.height = w, h
        if changed and IsVisible(self) then Fire(self, "OnSizeChanged", w, h) end
    end
    function frame:SetWidth(w)
        local changed = self.width ~= w
        self.width = w
        if changed and IsVisible(self) then Fire(self, "OnSizeChanged", w, self.height) end
    end
    function frame:SetHeight(h)
        local changed = self.height ~= h
        self.height = h
        if changed and IsVisible(self) then Fire(self, "OnSizeChanged", self.width, h) end
    end
    function frame:GetWidth()
        if self.pendingSize then
            self.pendingSize = false
            self.width = self.settledWidth or self.width
            Fire(self, "OnSizeChanged", self.width, self.height)
        end
        return self.width
    end
    function frame:GetHeight()
        if self.pendingSize then
            self.pendingSize = false
            self.width = self.settledWidth or self.width
            Fire(self, "OnSizeChanged", self.width, self.height)
        end
        return self.height
    end
    function frame:GetBottom() return 0 end
    function frame:GetParent() return self.parent end
    function frame:GetChildren() return unpack(self.children) end
    function frame:SetPoint() end
    function frame:SetAllPoints() end
    function frame:ClearAllPoints() end
    function frame:SetFrameLevel(level) self.level = level end
    function frame:GetFrameLevel() return self.level end
    function frame:SetFrameStrata(strata) self.strata = strata end
    function frame:EnableMouse() end
    function frame:EnableMouseWheel() end
    function frame:EnableKeyboard() end
    function frame:SetPropagateKeyboardInput() end
    function frame:SetClipsChildren() end
    function frame:SetScrollChild(child) self.scrollChild = child end
    function frame:GetScrollChild() return self.scrollChild end
    function frame:SetVerticalScroll(v) self.scroll = v end
    function frame:GetVerticalScroll() return self.scroll end
    function frame:SetAutoFocus() end
    function frame:SetMaxLetters() end
    function frame:SetTextInsets() end
    function frame:SetAltArrowKeyMode() end
    function frame:SetFocus() end
    function frame:ClearFocus() end
    function frame:SetText(text)
        self.text = tostring(text or "")
        Fire(self, "OnTextChanged", true)
    end
    function frame:GetText() return self.text end
    function frame:IsMouseOver() return false end
    function frame:RegisterEvent(ev) self.events[ev] = true end
    function frame:UnregisterEvent(ev) self.events[ev] = nil end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:GetScript(name) return self.scripts[name] end
    function frame:HookScript(name, fn)
        local prev = self.scripts[name]
        if prev then
            self.scripts[name] = function(...) prev(...) fn(...) end
        else
            self.scripts[name] = fn
        end
    end
    function frame:CreateTexture() return NewTexture(self) end
    function frame:CreateFontString() return NewFontString(self) end
    function frame:IsShown() return self.shown end
    function frame:IsVisible() return IsVisible(self) end
    function frame:SetShown(on)
        if on then self:Show() else self:Hide() end
    end
    function frame:Show()
        local was = self.shown
        self.shown = true
        if not was then
            Fire(self, "OnShow")
            for _, child in ipairs(self.children) do
                if child.shown then Fire(child, "OnShow") end
            end
        end
    end
    function frame:Hide()
        local was = self.shown
        self.shown = false
        if was then Fire(self, "OnHide") end
    end
    return frame
end

local origCreateFrame = CreateFrame
CreateFrame = NewFrame

local colors = {
    text = { 1, 1, 1 }, muted = { 0.6, 0.6, 0.6 }, accent = { 0.2, 0.6, 1 },
    coreGlow = { 0.2, 0.6, 1 }, coreShadow = { 0.04, 0.06, 0.09 },
}
local P = {
    Suite = {
        PixelLayoutRegion = function(region) return region end,
        HostBridge = { SyncScrollRange = Noop, MenuReducedMotion = function() return true end },
    },
    M = {
        scrollFrame = { GetBottom = function() return -420 end },
        nav = {},
    },
    W = {},
    T = {
        colors = colors,
        Font = function(parent, _, text) local fs = NewFontString(parent) fs:SetText(text) return fs end,
        Button = function(parent, text, w, h)
            local btn = NewFrame("Button", nil, parent)
            btn:SetSize(w, h)
            btn:SetText(text)
            return btn
        end,
        StyleScrollFrame = function(scroll)
            local bar = NewFrame("Frame", nil, scroll.parent)
            scroll:HookScript("OnShow", function(self)
                if self.resolveOnShow then
                    self.resolveOnShow = false
                    self.pendingSize = true
                end
                local child = self:GetScrollChild()
                if child then child:GetHeight() end
                -- Mirror MSUF_Menu2_Theme_Scroll.lua:160 triggering deferred rect resolution.
                self:GetHeight()
            end)
            return bar
        end,
    },
    HM = { SkipHistoryCheckpoint = Noop, ExcludeFromSearch = Noop },
    Tr = function(text) return text end,
    SetTranslatedText = function(font, text) font:SetText(text) end,
    Combat = function() return false end,
    PreviewInteraction = { Outline = Noop },
    EditorSettingRows = { FormatValue = function(_, v) return tostring(v) end },
    EditorSearch = {
        Fold = function(text) return tostring(text or ""):lower() end,
        LanguageStamp = function() return "enUS" end,
        QueryWords = function(q) return { q } end,
        Tier = function(item, q) return (item.hay or ""):find(q, 1, true) and 1 or nil end,
        Units = function(_, result)
            local units = {}
            for i, hit in ipairs(result.parts) do
                units[#units + 1] = {
                    partKey = hit.partKey, group = "main", tier = hit.tier, seq = i,
                    label = hit.label, hit = hit, partHit = true, settings = {},
                }
            end
            return units, {}
        end,
        COLOR_MARK = ":::",
    },
}

assert(loadfile(menu .. "BasicsPanel.lua"))("Options", P)
assert(loadfile(menu .. "ElementList.lua"))("Options", P)
assert(loadfile(menu .. "ElementListLayout.lua"))("Options", P)
assert(loadfile(menu .. "ElementListSearch.lua"))("Options", P)
assert(loadfile(menu .. "PageSearch.lua"))("Options", P)

local origLayoutResults = P.ElementList.LayoutResults
P.ElementList.LayoutResults = function(panel, width)
    layoutCalls = layoutCalls + 1
    lastLayoutWidth = width
    return origLayoutResults(panel, width)
end

local strip = NewFrame("Frame")
strip:SetSize(1205.5, 44)
strip.title = NewFontString(strip)
local flow = {}
local builder = {
    layoutEntries = flow,
    Section = function() flow[#flow + 1] = { frame = strip } return strip end,
    RelayoutCollapsibles = Noop,
}
P.PageSearch.Attach({}, builder, {
    title = "Test",
    groups = { { id = "main", title = "Main" } },
    Sections = function()
        return { { id = "sec1", title = "Status", group = "main", words = "status", rules = {} } }
    end,
})

local popup
for _, child in ipairs(strip.children) do
    if child.relayout then popup = child break end
end
local box = popup.find.box
assert(popup and popup.clip and popup.relayout and not popup:IsShown(), "PageSearch popup was not created hidden")
assert(popup.order == nil, "test precondition: PageSearch popup is not a parts list")

-- While the popup is still hidden, its strip supplies the first usable width.
P.BasicsPanel.Scroll(popup, 0)
assert(popup.content:GetWidth() == strip:GetWidth() - 2, "hidden PageSearch did not use the strip width")

-- Case 1: Opening the popup triggers OnShow -> Scroll.Refresh -> clip:GetHeight() -> OnSizeChanged
-- while clip transitions from 0 to a settled width that differs from strip:GetWidth() - 2.
popup.clip.width = 0
popup.clip.settledWidth = 1203.292114
popup.clip.resolveOnShow = true
layoutCalls, lastLayoutWidth = 0, nil
box:SetText("s")
assert(popup:IsShown(), "typing a query did not show the PageSearch popup")
assert(layoutCalls == 1 and lastLayoutWidth == 1203.292114,
    ("expected one layout at settled width 1203.292114, got %d calls at %s"):format(layoutCalls, tostring(lastLayoutWidth)))
assert(popup.laidClipWidth == 1203.292114, "PageSearch did not record laidClipWidth")

-- Case 2: Resizing the clip while the popup is visible uses panel.relayout instead of List.Layout.
layoutCalls, lastLayoutWidth = 0, nil
popup.clip:SetWidth(900)
assert(layoutCalls == 1 and lastLayoutWidth == 900 and popup.laidClipWidth == 900,
    ("resize did not relayout PageSearch popup at 900 (got %d calls at %s)"):format(layoutCalls, tostring(lastLayoutWidth)))

-- Case 3: Clearing the query hides the popup and resets laidClipWidth.
box:SetText("")
assert(not popup:IsShown() and popup.laidClipWidth == nil, "clearing the query did not hide the popup and clear laidClipWidth")

-- Case 4: Opening again when clip already equals the settled width still lays out once.
popup.clip.settledWidth = 900
popup.clip.resolveOnShow = true
layoutCalls, lastLayoutWidth = 0, nil
box:SetText("s")
assert(popup:IsShown() and layoutCalls == 1 and lastLayoutWidth == 900 and popup.laidClipWidth == 900,
    ("reopening popup laid out %d times at %s"):format(layoutCalls, tostring(lastLayoutWidth)))

-- Case 5: A cleared field has no result left for Enter and the arrows; the next query lists its own again.
local opened = 0
P.M.SearchBridge = { OpenSearchTarget = function() opened = opened + 1 return true, true, true end }
local function EmptyField(searchBox)
    for _ = 1, 2 do
        Fire(searchBox, "OnEnterPressed")
        assert(opened == 0, "Enter in an empty field opened a hidden result")
        Fire(searchBox, "OnArrowPressed", "DOWN")
    end
end
box:SetText("")
EmptyField(box)
box:SetText("s")
Fire(box, "OnEnterPressed")
assert(opened == 1, "Enter did not open the marked result")

-- The same field over a parts list: a miss offers MSUF's search, and Escape takes that offer away with the text.
P.T.controlHeights, P.T.EditorRole = { switchList = 16, buttonMini = 18 }, Noop
P.M.nav.searchBox, P.Suite.HostBridge.Namespace = NewFrame("EditBox"), Noop
GetTime = function() return 1 end
assert(loadfile(menu .. "ElementListOptions.lua"))("Options", P)
local list = P.ElementList.Build(NewFrame("Frame"), {}, { LIST = {}, GROUPS = {}, OPTIONS = { dimOff = true }, SEARCH = {
    Scope = function() return "one" end, Open = function() opened = opened + 1 return true end,
    Units = function(text)
        local hit = { partKey = "status", tier = 1 }
        return text == "status" and { { partKey = "status", group = "main", tier = 1, seq = 1, label = "Status", hit = hit,
            partHit = true, settings = {} } } or {}, {}
    end,
} }, { title = "Test" })
list.clip:SetSize(250, 400)
opened = 0
list.find.box:SetText("status")
list.find.box:SetText("")
EmptyField(list.find.box)
list.find.box:SetText("nothing here")
assert(list.find.everywhere:IsVisible(), "a miss does not offer MSUF's search")
Fire(list.find.box, "OnEscapePressed")
assert(not list.find.everywhere:IsVisible(), "the offer to search everywhere stands over the parts list")

CreateFrame = origCreateFrame
print("ok   suite_page_search_contract")
