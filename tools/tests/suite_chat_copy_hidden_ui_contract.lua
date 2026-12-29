-- The chat copy window while the whole UI is hidden: Alt+Z (binding TOGGLEUI), a cinematic or a movie hides
-- UIParent. The client then runs OnHide on every visible frame below it and OnShow when it returns, while the
-- frames' own shown flags stay set, and Hide on a frame nobody sees runs no OnHide.
local root = assert(arg[1], "suite root required")

------------------------------------------------------------------ client model
local NO_OPS = { "SetSize", "SetWidth", "SetHeight", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetFrameStrata",
    "SetFrameLevel", "EnableMouse", "SetClampedToScreen", "SetMovable", "RegisterForDrag", "SetColorTexture", "SetTexture",
    "SetTextColor", "SetJustifyH", "SetMaxLines", "SetAutoFocus", "SetMaxBytes", "SetTextInsets", "SetBackdrop",
    "SetBackdropColor", "SetBackdropBorderColor" }
local INPUT_ART = { "CharCount", "TopLeftTex", "TopTex", "TopRightTex", "LeftTex", "MiddleTex", "RightTex",
    "BottomLeftTex", "BottomTex", "BottomRightTex" }
local regions, Methods = {}, {}
for _, name in ipairs(NO_OPS) do Methods[name] = function() end end
local Meta = { __index = Methods }
GameTooltip = {
    shown = false,
    owner = nil,
    SetOwner = function(self, owner) self.owner = owner end,
    SetText = function(self, text) self.text = text end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
    IsOwned = function(self, owner) return self.shown and self.owner == owner end,
    IsForbidden = function() return false end,
}

local function Region(parent)
    local region = setmetatable({ parent = parent, shown = true, enabled = true, scripts = {}, text = "" }, Meta)
    regions[#regions + 1] = region
    return region
end
function Methods:IsShown() return self.shown end
function Methods:IsVisible()
    local region = self
    while region do
        if not region.shown then return false end
        region = region.parent
    end
    return true
end
-- The client tells each region whose visibility changed.
function Methods:SetShown(shown)
    if self.shown == shown then return end
    local seen = {}
    for i, region in ipairs(regions) do seen[i] = region:IsVisible() end
    self.shown = shown
    for i = 1, #seen do
        local region = regions[i]
        local visible = region:IsVisible()
        local script = region.scripts[visible and "OnShow" or "OnHide"]
        if visible ~= seen[i] and script then script(region) end
    end
end
function Methods:Show() self:SetShown(true) end
function Methods:Hide() self:SetShown(false) end
function Methods:GetParent() return self.parent end
function Methods:SetScript(name, callback) self.scripts[name] = callback end
function Methods:SetEnabled(enabled) self.enabled = enabled end
function Methods:GetFrameLevel() return 1 end
function Methods:CreateTexture() return Region(self) end
function Methods:CreateFontString() return Region(self) end
function Methods:SetText(text)
    self.text = text or ""
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function Methods:GetText() return self.text end
function Methods:SetFocus() self.focused = true end
function Methods:ClearFocus() self.focused = false end
function Methods:HighlightText() self.highlighted = true end
-- The mouse reaches only what is on screen.
function Methods:Click()
    assert(self:IsVisible() and self.enabled, "nobody can click this")
    self.scripts.OnClick(self, "LeftButton")
end

local function CreateFrame(_, _, parent, template)
    local frame = Region(parent)
    if template and template:find("InputScrollFrameTemplate", 1, true) then
        frame.EditBox = Region(frame)
        for _, key in ipairs(INPUT_ART) do frame[key] = Region(frame) end
    end
    return frame
end

------------------------------------------------------------------ the chat addon
local function World(flavor)
    regions = {}
    ChatFrameUtil = {}
    UIParent = Region()
    local W = {}
    function W.Check(value, message) assert(value, flavor .. ": " .. message) end
    function W.Equal(actual, expected, message)
        W.Check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
    local S = { Text = function(text) return text end, SetFont = function() end, CreateFrame = CreateFrame,
        CreateTexture = function(parent) return Region(parent) end, CreateFontString = function(parent) return Region(parent) end,
        Number = function(value) return type(value) == "number" end, RGB = function() return 1, 1, 1 end,
        PublicText = function(value) return type(value) == "string" and value or nil end,
        ToolListWindow = { Open = function(_, spec) W.archive = spec end, Refresh = function() end, Close = function() end } }
    local NS = { Client = { isForever = flavor == "Forever" },
        Safety = { IsForbidden = function() return false end,
            HideOwnedTooltip = function(owner)
                if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
            end },
        HostBridge = { WatchMenuAppearance = function() end, MenuColor = function() end, MenuMaterial = function() end,
            MenuInput = function() end, MenuButton = function() end, MenuCloseButton = function() end },
        Shape = { Family = function() return "square" end } }
    assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
    local P = { NS = NS, Suite = S }
    assert(loadfile(root .. "/MSUF_Suite_Modules/Dialogs.lua"))("MSUF_Suite_Modules", P)
    for _, file in ipairs({ "Shared.lua", "Copy.lua", "History.lua", "HistoryBrowser.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file))("MSUF_Suite_Chat", P)
    end
    local C, M = P.Chat, P.Chat.M
    C.ClearPrivateReplays = function() end
    C.MaskWhispers = function() return W.maskWhispers == true end
    M.config = { copyMessages = true }
    local chat, reads = Region(UIParent), 0
    function chat.GetNumMessages() return 25 end
    function chat.GetMessageInfo(_, index)
        reads = reads + 1
        return "Chat line " .. index
    end
    local visual = {}
    function W.Copy() C.ApplyCopyButton(M, visual, chat, 24) end
    W.Copy()
    W.C, W.M = C, M
    function W.Reads() return reads end
    function W.HideUI() UIParent:Hide() end
    function W.ShowUI() UIParent:Show() end
    function W.AltZ() W.HideUI() W.ShowUI() end
    function W.Open()
        visual.copyButton:Click()
        W.panel = M.copyDialog
        W.Listed(25, 10, "fixture: the Copy button lists the chat")
        return W.panel
    end
    -- The page starts with the line `newest` and shows `count` lines.
    function W.Listed(newest, count, message)
        for i, row in ipairs(W.panel.rows) do
            W.Equal(row:IsVisible() and row.label:GetText() or nil, i <= count and "Chat line " .. newest - i + 1 or nil,
                message .. ", row " .. i)
        end
    end
    -- A closed window keeps nothing it showed, in no field and in no text.
    function W.Forgotten(panel, message)
        W.Check(not panel:IsShown(), message .. " left the window open")
        if panel == M.copyDialog then W.Check(not M.copyOpen, message .. " kept the copy subscription") end
        for _, key in ipairs({ "chatFrame", "lines", "matches", "searchLines", "allOpen" }) do
            W.Check(panel[key] == nil, message .. " kept " .. key)
        end
        for _, region in ipairs(regions) do
            local parent = region
            while parent and parent ~= panel do parent = parent.parent end
            if parent then W.Check(not region.text:find("line %d") and not region.text:find("example.org"), message .. " kept chat text") end
        end
        for _, row in ipairs(panel.rows) do W.Check(row.message == nil, message .. " kept a line") end
        W.Check(not panel.search or panel.search:GetText() == "", message .. " kept the search")
        W.Check(not panel.allView or not panel.allView:IsShown() and panel.edit:IsShown(), message .. " left the Copy all page open")
    end
    return W
end

------------------------------------------------------------------ cases
local cases = {}
local function Case(run) cases[#cases + 1] = run end

Case(function(W)
    local panel = W.Open()
    panel.next:Click()
    panel.rows[2]:Click()
    local reads = W.Reads()
    W.AltZ()
    W.Listed(15, 10, "the page came back without its lines")
    W.Check(panel.counter:GetText() == "11–20 of 25" and panel.edit:GetText() == "Chat line 14", "the chosen line is gone")
    panel.next:Click()
    W.Listed(5, 5, "Next is dead after a hidden UI")
    W.AltZ()
    panel.previous:Click()
    W.Listed(15, 10, "Previous is dead after a hidden UI")
    W.Equal(W.Reads(), reads, "the chat was read again, so the copied page can change under the player")
end)

Case(function(W)
    local panel = W.Open()
    panel.search:SetText("LINE 2")
    W.Equal(panel.counter:GetText(), "1–7 of 7", "fixture: the search finds 2 and 20 to 25")
    W.AltZ()
    W.Check(panel.search:GetText() == "LINE 2" and panel.rows[7].label:GetText() == "Chat line 2" and panel.rows[7]:IsVisible()
        and not panel.rows[8]:IsVisible(), "a hidden UI dropped the search")
    panel.search:SetText("line 1")
    W.Equal(panel.rows[1].label:GetText(), "Chat line 19", "the search is dead after a hidden UI")
end)

Case(function(W)
    local panel = W.Open()
    panel.copyAll:Click()
    local text = panel.allView.EditBox:GetText()
    W.Check(text:find("^Chat line 1\n") and text:find("\nChat line 25$"), "fixture: Copy all lists the chat")
    W.AltZ()
    W.Check(panel.allView:IsVisible() and panel.allView.EditBox:GetText() == text, "Copy all came back empty")
    panel.copyAll:Click()
    W.Listed(25, 10, "the way back from Copy all is dead after a hidden UI")
    panel.copyAll:Click()
    W.Equal(panel.allView.EditBox:GetText(), text, "Copy all is dead after a hidden UI")
end)

Case(function(W)
    W.C.ShowURL("https://example.org/x")
    local panel = W.M.copyDialog
    W.AltZ()
    W.Check(panel:IsVisible() and panel.edit:GetText() == "https://example.org/x", "a copied link came back empty")
    W.C.ShowChatTranscript("line 1\nline 2")
    W.AltZ()
    W.Check(panel.allView:IsVisible() and panel.allView.EditBox:GetText() == "line 1\nline 2", "a saved conversation came back empty")
end)

-- A window nobody sees holds no keyboard.
Case(function(W)
    local panel = W.Open()
    panel.rows[1]:Click()
    panel.search:SetFocus()
    W.Check(panel.edit.focused, "fixture: the chosen line has the keyboard")
    W.HideUI()
    W.Check(not panel.edit.focused and not panel.search.focused, "the hidden window still takes the keyboard")
    W.ShowUI()
    panel.copyAll:Click()
    W.Check(panel.allView.EditBox.focused, "fixture: Copy all has the keyboard")
    W.HideUI()
    W.Check(not panel.allView.EditBox.focused, "the hidden Copy all page still takes the keyboard")
end)

-- Opened again over an open window: nothing of the page before is left.
Case(function(W)
    local panel = W.Open()
    panel.search:SetText("line 7")
    panel.copyAll:Click()
    W.AltZ()
    W.Open()
    W.Check(panel.search:GetText() == "" and not panel.allView:IsShown(), "the page before is still there")
end)

-- Every way out empties the window, seen or under a hidden UI.
local PAGES = {
    list = function(W) return W.Open() end,
    search = function(W)
        W.Open().search:SetText("line 7")
        return W.panel
    end,
    ["Copy all"] = function(W)
        W.Open().copyAll:Click()
        return W.panel
    end,
    conversation = function(W)
        W.C.ShowChatTranscript("line 1\nline 2")
        return W.M.copyDialog
    end,
}
local EXITS = {
    ["clearing the saved chat"] = function(W) W.C.HistoryCleared() end,
    ["the end of private views"] = function(W)
        W.maskWhispers = true
        W.C.ClosePrivateViews()
        W.maskWhispers = false
    end,
}
Case(function(W)
    local panel = W.Open()
    W.HideUI()
    W.C.ClosePrivateViews()
    W.Check(W.M.copyOpen, "hiding the UI dropped the copy subscription")
    W.ShowUI()
    W.Check(panel:IsVisible(), "a setting that leaves whispers readable closed the copy window")
    W.Listed(25, 10, "a setting that leaves whispers readable cleared the lines")
end)

for page, open in pairs(PAGES) do
    Case(function(W)
        for what, exit in pairs(EXITS) do
            for _, hidden in ipairs({ false, true }) do
                local panel = open(W)
                if hidden then W.HideUI() end
                exit(W)
                W.Forgotten(panel, what .. " (" .. page .. (hidden and ", hidden UI)" or ")"))
                W.ShowUI()
                W.Check(not panel:IsVisible(), what .. " under a hidden UI left the window open")
            end
        end
        local panel = open(W)
        W.AltZ()
        panel.close:Click()
        W.Forgotten(panel, "the close button after a hidden UI (" .. page .. ")")
    end)
end

Case(function(W)
    local panel = W.Open()
    W.HideUI()
    W.M.config.copyMessages = false
    W.Copy()
    W.Forgotten(panel, "switching Copy off under a hidden UI")
end)

-- The window for one saved message has no lines and no search.
Case(function(W)
    W.M:OpenHistory(false)
    W.archive.actions[1].run(nil, { text = "Saved line 1" })
    local saved = W.M.savedCopyDialog
    W.AltZ()
    W.Check(saved:IsVisible() and saved.edit:GetText() == "Saved line 1", "a saved message came back empty")
    W.HideUI()
    W.archive.onHide()
    W.Forgotten(saved, "closing the saved chat under a hidden UI")
end)

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    for _, run in ipairs(cases) do run(World(flavor)) end
end
print("suite_chat_copy_hidden_ui_contract: " .. #cases .. " cases ok")
