local _, P = ...
local NS, M, T, Tr = P.Suite, P.M, P.T, P.Tr
local ID = "afkScreen"
local Editor = {}
P.AFKEditor = Editor

function Editor.Runtime()
    if P.Combat() then return end
    if not NS.Client.IsAddOnLoaded("MSUF_Suite_HUD") then C_AddOns.LoadAddOn("MSUF_Suite_HUD") end
    return NS.AFKView
end

function Editor.Test()
    if not Editor.Runtime() then return end
    local restore
    local started = NS.TestAFKScreen(function() if restore then restore() end end)
    if not started then return end
    restore = NS.HostBridge.ParkAFKMenu()
    return true
end

local function Layout() return P.Get(ID, "layout") end
local function Key(suffix)
    local def = NS.AFKLayouts[Layout()]
    if def[6] or (suffix ~= "Variant" and suffix ~= "X" and suffix ~= "Y") then return def[1] .. suffix end
end
local function Read(suffix, fallback)
    local key = Key(suffix)
    if key then return P.Get(ID, key) end
    return fallback
end
local function Write(suffix, value)
    local key = Key(suffix)
    if key then P.Set(ID, key, value) end
end

local function Frame(parent)
    return NS.PixelLayoutRegion(CreateFrame("Frame", nil, parent))
end
local function Block(parent, x, y, w, h, color, a)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    t:SetSize(w, h)
    t:SetColorTexture(color[1], color[2], color[3], a or 1)
    return t
end
local function Title(parent, text, y, small)
    local fs = T.Font(parent, small and "GameFontHighlightSmall" or "GameFontNormal", text,
        small and T.colors.muted or T.colors.title)
    fs:SetPoint("TOPLEFT", 12, -y)
    return fs
end

-- Static wireframes keep the selector cheap even on a character with full gear.
-- The live canvas is the only one that creates a model or reads inventory.
local diagrams = {
    { 28, 4, 8, 28, 4, 6, 18, 3, 42, 6, 18, 3, 4, 13, 18, 15, 42, 13, 18, 15 },
    { 43, 4, 9, 28, 6, 9, 24, 4, 6, 17, 18, 2, 6, 23, 24, 2 },
    { 29, 4, 6, 21, 4, 27, 56, 1, 4, 30, 18, 2, 42, 30, 18, 2 },
    { 13, 4, 8, 28, 34, 11, 24, 9, 39, 23, 19, 2, 43, 28, 15, 1 },
    { 28, 8, 8, 24, 22, 3, 20, 2, 17, 9, 4, 21, 43, 9, 4, 21 },
    { 16, 10, 32, 4, 22, 17, 20, 1, 5, 29, 14, 2, 25, 29, 14, 2, 45, 29, 14, 2 },
    { 5, 23, 8, 8, 15, 23, 19, 3, 15, 29, 12, 1 },
}
-- Bind to the tile, not the current selection. The layout and master switch
-- are shared and never belong to a preset's undo step.
local function PresetReset(button, index, label)
    local prefix = NS.AFKLayouts[index][1]
    local rules = {}
    for _, rule in ipairs(P.catalog[ID].controls) do
        if rule.hidden and rule.key:sub(1, #prefix) == prefix then rules[#rules + 1] = rule end
    end
    button.presetRules = rules
    local reset = P.EditorSettingRows.ResetButton(button, function()
        if P.Combat() then return end
        local config, changes = P.S.Config(ID), {}
        for _, rule in ipairs(rules) do
            local value = config[rule.key]
            if value ~= nil and value ~= rule.default then changes[rule.key] = rule.default end
        end
        if next(changes) then P.SetMany(ID, changes, Tr("Reset %s"):format(Tr(label))) end
    end)
    reset:ClearAllPoints()
    reset:SetPoint("RIGHT", button, "RIGHT", -4, 0)
    reset:SetSize(24, 26)
    M.AddTooltip(reset, Tr("Reset settings"), Tr(label))
    reset:Hide()
    button.presetReset = reset
end

local function PresetChanged(button, config)
    for _, rule in ipairs(button.presetRules) do
        local value = config[rule.key]
        if value ~= nil and value ~= rule.default then return true end
    end
    return false
end

local function Tile(parent, index, label)
    local button = T.Button(parent, "", 206, 62, { noSearch = true })
    local art = Frame(button)
    art:SetSize(64, 36)
    art:SetPoint("LEFT", 10, 0)
    Block(art, 0, 0, 64, 36, { .012, .023, .04 })
    local diagram = diagrams[index]
    for i = 1, #diagram, 4 do
        Block(art, diagram[i], diagram[i + 1], diagram[i + 2], diagram[i + 3],
            i == 1 and T.colors.accent or T.colors.text, i == 1 and .9 or .55)
    end
    local name = T.Font(button, "GameFontHighlightSmall", label, T.colors.text)
    name:SetPoint("LEFT", art, "RIGHT", 8, 0)
    name:SetPoint("RIGHT", -30, 0)
    name:SetJustifyH("LEFT")
    PresetReset(button, index, label)
    button.stripe = Block(button, 0, 0, 3, 62, T.colors.accent)
    button:SetScript("OnClick", function()
        if not P.Combat() and Layout() ~= index then P.Set(ID, "layout", index) end
    end)
    return button
end

-- Menu2's standard label proxy extends to the right of the switch. Own one
-- left-facing hit rectangle here so it cannot cover the next header button.
local function LeftSwitch(parent, label, width, align)
    local widget = P.W.SwitchAt(parent, Tr(label), 0, 0, width, "HIDDEN")
    local text = widget.text
    text:ClearAllPoints()
    text:SetPoint("RIGHT", widget, "LEFT", -8, 0)
    text:SetWidth(width)
    text:SetJustifyH(align)
    text:Show()
    widget:ClearAllPoints()
    widget:SetHitRectInsets(-width - 10, -3, -5, -5)
    return widget
end

local function Switch(ctx, parent, label, y, get, set, meta)
    local widget = LeftSwitch(parent, label, 164, "LEFT")
    widget:SetPoint("TOPLEFT", 186, -y)
    return M.BindBoolWidget(ctx, widget, get, set, meta)
end

local function Field(ctx, parent, i, name, y)
    local function Get() return NS.AFKFieldOn(Read("Fields", 0), i) end
    return Switch(ctx, parent, name, y, Get, function(value)
        if Get() ~= value then Write("Fields", Read("Fields", 0) + (value and 1 or -1) * 2 ^ (i - 1)) end
    end)
end

function Editor.Header(ed, holder)
    local test = holder.topActions.testAFK
    test:SetHitRectInsets(-4, -4, -5, -5)
    local control = LeftSwitch(holder, "Enabled", 94, "RIGHT")
    control:SetPoint("RIGHT", holder, "TOPRIGHT", -12, -26)
    test:ClearAllPoints()
    test:SetPoint("RIGHT", control, "LEFT", -116, 0)
    ed.enabled = M.BindBoolWidget(ed.ctx, control, function() return P.Get(ID, "enabled") end,
        function(v) P.Set(ID, "enabled", v) end, P.Meta("suite_hud", ID, "enabled", "setting", "suite_hud_afkScreen_module"))
end

function Editor.ShowText(ed, show)
    if show and not ed.typography then
        local panel = Frame(ed.contents)
        panel:SetPoint("TOP", ed.contents, "TOP", 0, -42)
        panel:SetSize(236, 470)
        local rules = P.SectionRules(ID, "type")
        local bottom = P.RuleGrid(ed.ctx, panel, "suite_hud", ID, rules, 0, 204, nil, "suite_hud_afkScreen_afk_text", 1, nil, true)
        if bottom < -470 then panel:SetScale(470 / -bottom) end
        ed.typography = panel
    end
    ed.options:SetShown(not show)
    if ed.typography then ed.typography:SetShown(show) end
    ed.textButton:SetAlpha(show and 1 or .75)
    ed.contentButton:SetAlpha(show and .75 or 1)
    return show and ed.typography or ed.contents
end

local function Content(ed, parent)
    local contents = T.Button(parent, "Contents", 116, 24, { noSearch = true })
    local text = T.Button(parent, "Text", 92, 24, { noSearch = true })
    contents:SetPoint("TOPLEFT", 12, -8)
    text:SetPoint("LEFT", contents, "RIGHT", 4, 0)
    contents:SetScript("OnClick", function() Editor.ShowText(ed, false) end)
    text:SetScript("OnClick", function() Editor.ShowText(ed, true) end)
    ed.contentButton, ed.textButton = contents, text
    text:SetAlpha(.75)
    local body = Frame(parent)
    body:SetAllPoints(parent)
    ed.fields, ed.options = {}, body
    local headings = { [1] = "Character", [6] = "World", [10] = "Time and text" }
    local y = 41
    for i, field in ipairs(NS.AFKFields) do
        if headings[i] then
            Block(body, 12, y, 210, 1, T.colors.muted, .25)
            Title(body, headings[i], y + 9, true)
            y = y + 32
        end
        ed.fields[i] = Field(ed.ctx, body, i, field[2], y)
        y = y + 28
    end
    ed.camera = Switch(ed.ctx, body, "Camera orbit", y, function() return Read("Camera", true) end,
        function(value) Write("Camera", value) end)
end

local function Accent(ed, parent)
    local dots = P.EditorChips.Dots(parent, function() return Tr("Accent color") end)
    dots:SetPoint("TOPRIGHT", -12, -13)
    dots:Show()
    local line = dots:CreateTexture(nil, "OVERLAY")
    line:SetPoint("BOTTOMLEFT", 5, 2)
    line:SetPoint("BOTTOMRIGHT", -5, 2)
    line:SetHeight(2)
    dots:SetScript("OnClick", function()
        local key = Key("Accent")
        if not key then return end
        local color = setmetatable({ hidden = false }, { __index = P.catalog[ID].rules[key] })
        P.OpenRuleColors(dots, "Accent color", ID, { color }, function() return Key("Accent") == key end)
    end)
    local reset = P.EditorSettingRows.ResetButton(parent, function()
        local key = Key("Accent")
        if key then Write("Accent", P.catalog[ID].rules[key].default) end
    end)
    reset:ClearAllPoints()
    reset:SetPoint("RIGHT", dots, "LEFT", -3, 0)
    ed.dots, ed.line, ed.reset = dots, line, reset
end

local function ApplyText(value)
    local key = Key("Message")
    if not key then return end
    local mask = Read("Fields")
    local changes = { [key] = value or "" }
    if value and value ~= "" and not NS.AFKFieldOn(mask, 12) then changes[Key("Fields")] = mask + 2048 end
    P.SetMany(ID, changes, Tr("Custom text"))
end

local function Variant(ed, parent)
    local choices = {}
    for i, def in ipairs(NS.AFKLayouts) do
        choices[i] = {}
        for j, label in ipairs(def[6] or {}) do choices[i][j] = { value = j, text = Tr(label) } end
    end
    local function Changes(value)
        local key = Key("Variant")
        if key then return { [key] = value, [Key("X")] = -1, [Key("Y")] = -1 } end
    end
    ed.variant = M.BindDropdownAt(ed.ctx, parent, "", 276, -9, function() return choices[Layout()] end, 150,
        function() return Read("Variant", 1) end, function(value)
            local changes = Changes(value)
            if changes then P.SetMany(ID, changes) end
        end)
    if P.supportsDropdownPreview then
        P.BindDropdownPreview(ed.variant, { previewModule = ID, previewKey = function() return Key("Variant") end, previewValues = Changes })
    end
    ed.variantLabel = T.Font(parent, "GameFontHighlightSmall", "", T.colors.muted)
    ed.variant:ClearAllPoints()
    ed.variant:SetPoint("TOPLEFT", 276, -8)
    ed.variantLabel:SetPoint("RIGHT", ed.variant, "LEFT", -6, 0)
    ed.variantLabel:SetWidth(125)
    ed.variantLabel:SetJustifyH("RIGHT")
    ed.center = P.EditorSettingRows.ResetButton(parent, function()
        if Key("X") then P.SetMany(ID, { [Key("X")] = -1, [Key("Y")] = -1 }) end
    end)
    ed.center:ClearAllPoints()
    ed.center:SetPoint("TOPLEFT", 120, -100)
    M.AddTooltip(ed.center, Tr("Reset position"), Tr("Character model"))
end

local function Appearance(ed, container)
    local box = Frame(container:GetParent())
    box:SetPoint("TOPLEFT", container, "BOTTOMLEFT", 0, 0)
    box:SetPoint("TOPRIGHT", container, "BOTTOMRIGHT", 0, 0)
    box:SetHeight(214)
    local parent = Frame(box)
    parent:SetSize(512, 214)
    parent:SetPoint("TOP")
    ed.style, ed.styleBox = parent, box
    Title(parent, "Appearance", 13)
    Accent(ed, parent)
    Variant(ed, parent)
    local function Slider(key, label, y, low, high, default)
        Title(parent, label, y, true)
        local slider = M.BindSliderAt(ed.ctx, parent, "", 148, 29 - y, low, high, 1, 344,
            function() return Read(key, default) end, function(value) Write(key, value) end, { step = 1, roundStep = true })
        P.StyleMenuControl(slider)
        return slider
    end
    ed.dim = Slider("Dim", "Dimming", 55, 0, 90, 0)
    ed.scale = Slider("Scale", "Model size", 105, 60, 115, 100)
    Title(parent, "Custom text", 163, true)
    local input = M.BindTextInputAt(ed.ctx, parent, "", 148, -154 + (P.W.TEXT_INPUT_OFFSET or 22), 344,
        function() return Read("Message", "") end, ApplyText, true)
    P.StyleMenuControl(input)
    input:SetMaxLetters(44)
    if input.SetMaxBytes then input:SetMaxBytes(177) end
    P.SetTextPlaceholder(input, "Be right back.")
    ed.input = input
end

local function Refresh(ed)
    local config = P.S.Config(ID)
    local index = config.layout or 1
    local def = NS.AFKLayouts[index]
    for _, button in ipairs(ed.tiles) do
        local changed = PresetChanged(button, config)
        if button.presetChanged ~= changed then
            button.presetChanged = changed
            button.presetReset:SetShown(changed)
        end
    end
    if ed.selected ~= index then
        ed.selected = index
        for i, button in ipairs(ed.tiles) do
            button.stripe:SetShown(i == index)
            button:SetAlpha(i == index and 1 or .76)
        end
        ed.variant:SetShown(index > 1)
        ed.variantLabel:SetShown(index > 1)
        if index > 1 then P.SetTranslatedText(ed.variantLabel, Tr(def[5])) end
    end
    local prefix = def[1]
    local color = config[prefix .. "Accent"] or def[4]
    if ed.color ~= color then
        ed.color = color
        ed.line:SetColorTexture(NS.RGB(color))
    end
    local changed = color ~= def[4]
    if changed ~= ed.changed then
        ed.changed = changed
        ed.reset:SetShown(changed)
    end
    local moved = index > 1 and ((config[prefix .. "X"] or -1) >= 0 or (config[prefix .. "Y"] or -1) >= 0)
    if ed.moved ~= moved then
        ed.moved = moved
        ed.center:SetShown(moved)
    end
end

local function Column(host, anchor, width, height)
    local box = Frame(host)
    box:SetAllPoints(anchor)
    local backdrop = box:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints(box)
    backdrop:SetColorTexture(.025, .038, .046, .9)
    local panel = Frame(box)
    panel:SetSize(width, height)
    panel:SetPoint("TOP")
    local function Size()
        local w, h = box:GetWidth(), box:GetHeight()
        if w > 0 and h > 0 then panel:SetScale(math.min(1.15, w / width, h / height)) end
    end
    box:SetScript("OnSizeChanged", Size)
    Size()
    return panel
end

function Editor.Attach(page, shell)
    local ed = { ctx = page.ctx, tiles = {} }
    shell.afkEditor = ed
    ed.list = Column(shell.body, shell.elementPanel, 220, 520)
    ed.contents = Column(shell.body, shell.inspector, 236, 520)
    Title(ed.list, "Layout", 12)
    for i, label in ipairs(P.catalog[ID].rules.layout.choices) do
        local tile = Tile(ed.list, i, label)
        tile:SetPoint("TOP", 0, -40 - (i - 1) * 68)
        ed.tiles[i] = tile
    end
    Content(ed, ed.contents)
    Appearance(ed, page.hudPreviews.afkScreen.container)
    local function Size()
        local width = ed.styleBox:GetWidth()
        if width > 0 then ed.style:SetScale(math.min(1, width / 512)) end
    end
    ed.styleBox:SetScript("OnSizeChanged", Size)
    function shell:Paint()
        self.elementPanel:Hide()
        self.inspector:Hide()
        Size()
        Refresh(ed)
    end
    M.TrackRefresh(page.ctx, function()
        if shell.body:IsVisible() and not P.Combat() then Refresh(ed) end
    end)
    shell.body:HookScript("OnShow", function() shell:Paint() end)
    shell:Paint()
end
