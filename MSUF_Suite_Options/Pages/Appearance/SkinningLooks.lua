local _, P = ...
-- Skinning owns a separate profile. A named look goes through the engine once, including
-- its global Suite look. Restoring Current changes only the fields those choices touched.
local Suite, Store, Tr = P.Suite, P.SkinningStore, P.Tr
local Looks = {}
P.SkinningLooks = Looks
local ORDER = { "midnightDark", "midnight", "cleanModern", "classColor", "foreverGlass", "modernUI2010" }
local CURRENT = P.LookPage.CURRENT
local memory

local function Fields(source, keys)
    local result = {}
    for key in pairs(keys) do result[key] = source[key] end
    return result
end

local function Capture(skin)
    local db, preset = skin.DB, skin.LookPresets[ORDER[1]]
    local theme = Fields(db.theme, preset.appearance)
    theme.look, theme.preset, theme.colors = db.theme.look, db.theme.preset, Suite.CopyValue(db.theme.colors)
    local live = db.icons.microMenu
    local micro = { preset = live.preset }
    for _, key in ipairs(skin.MicroMenuLookKeys) do micro[key] = live[key] end
    return { theme = theme, geometry = Fields(db.geometry, preset.geometry), micro = micro }
end

local function Memory(skin)
    local profile, name = Suite.Database.GetActiveProfileName(), skin.Database.GetActiveProfileName()
    if not memory or profile ~= memory.profile or name ~= memory.name then
        memory = { profile = profile, name = name, original = Capture(skin), modules = {},
            named = {}, globalLook = Suite.DB.suite.globalLook, hadRecords = Suite.DB.suite.moduleLooks ~= nil }
    end
    return memory
end

local function Matches(target, values)
    for key, value in pairs(values) do
        if type(value) == "table" then
            if not target[key] or not Matches(target[key], value) then return false end
        elseif target[key] ~= value then return false end
    end
    return true
end

local function Wears(skin, snapshot)
    return Matches(skin.DB.theme, snapshot.theme) and Matches(skin.DB.geometry, snapshot.geometry)
        and Matches(skin.DB.icons.microMenu, snapshot.micro)
end

-- Ask the same catalog painter which module settings will change, without applying a module.
-- Remember their first values across successive choices, including hand-tuned module colors.
-- Modules that are off count too: switched on later, they adopt the picked look (Suite.lua AdoptLook).
local function RememberModules(state, key)
    local db, looks = Suite.DB.suite, Suite.SuiteLooks
    for _, id in ipairs(Suite.SuiteOrder) do
        local config = P.S.Config(id)
        if config and looks.Supports(id) then
            local changes = setmetatable({}, { __index = config })
            looks.ApplyToConfig(id, changes, key)
            local saved = state.modules[id]
            if not saved then
                saved = { look = db.moduleLooks and db.moduleLooks[id], values = {} }
                state.modules[id] = saved
            end
            for field in pairs(changes) do
                if saved.values[field] == nil then saved.values[field] = config[field] end
            end
        end
    end
end

local function Restore(skin, state)
    local db, saved = Suite.DB.suite, state.original
    state.preferred = nil
    db.globalLook = state.globalLook
    for id, entry in pairs(state.modules) do
        local config = db.modules[id]
        if db.moduleLooks then db.moduleLooks[id] = entry.look end
        if config and not Matches(config, entry.values) then
            for field, value in pairs(entry.values) do config[field] = value end
            if config.enabled then P.S.Apply(id) end
        end
    end
    if not state.hadRecords and db.moduleLooks and not next(db.moduleLooks) then db.moduleLooks = nil end
    for field, value in pairs(saved.theme) do skin.DB.theme[field] = Suite.CopyValue(value) end
    for field, value in pairs(saved.geometry) do skin.DB.geometry[field] = value end
    for field, value in pairs(saved.micro) do skin.DB.icons.microMenu[field] = value end
    Suite.Registry.NotifyListeners("look", db.globalLook)
    skin.Registry.QueueRefresh()
    skin.Registry.NotifyListeners("theme", "look")
    return true
end

-- Factory plates and the experience bar keep their own art under the starting look.
-- Only a difference from both the palette and those defaults calls for a fresh application.
local function AlreadyApplied(skin, key)
    local db, looks = Suite.DB.suite, Suite.SuiteLooks
    local shared = looks.indexes[key]
    if key ~= skin.DB.theme.look or (shared and key ~= db.globalLook) then return false end
    local probe = { theme = {}, geometry = {}, icons = { microMenu = {} } }
    if not skin.Theme.StyleProfile(probe, key) then return false end
    if not Matches(skin.DB, probe) then
        -- A Micro Bar preset aligns the Retail panel, while factory spacing can still be untouched.
        local micro = setmetatable(probe.icons.microMenu, { __index = skin.DB.icons.microMenu })
        if not skin.AlignRetailPanelMicroBar(micro) or not Matches(skin.DB, probe) then return false end
    end
    if not shared then return true end
    local defaults
    for _, id in ipairs(Suite.SuiteOrder) do
        local config = db.modules[id]
        if config and config.enabled and looks.Supports(id) then
            local changes = setmetatable({}, { __index = config })
            if looks.ApplyToConfig(id, changes, key) then
                if key ~= "cleanModern" or db.resetPreset then return false end
                defaults = defaults or Suite.Presets.PageDefaults()
                for field in pairs(changes) do
                    if not defaults[id] or defaults[id][field] ~= config[field] then return false end
                end
            end
        end
    end
    return true
end

local function Selected(skin, state)
    if Wears(skin, state.original) and Suite.DB.suite.globalLook == state.globalLook then
        local db = Suite.DB.suite
        local same = true
        for id, entry in pairs(state.modules) do
            if (db.moduleLooks and db.moduleLooks[id]) ~= entry.look or not Matches(db.modules[id], entry.values) then same = false break end
        end
        if same then
            if state.preferred == skin.DB.theme.look then
                -- A no-op pick has no module snapshot. Recheck it only after another edit.
                if state.checked and state.checked ~= P.dataRevision and not P.Combat() then
                    if not AlreadyApplied(skin, state.preferred) then
                        state.preferred = nil
                        return CURRENT
                    end
                    state.checked = P.dataRevision
                end
                return state.preferred
            end
            return CURRENT
        end
    end
    local name, modules = skin.DB.theme.look, Suite.DB.suite.modules
    local shared = Suite.SuiteLooks.indexes[name]
    local wear = state.named[name]
    if not (wear and (not shared or Suite.DB.suite.globalLook == name) and Wears(skin, wear)) then return end
    -- A module edited after the pick (a bag color) unmarks the card, so a click applies the look again.
    for id, values in pairs(wear.modules) do
        if not Matches(modules[id] or {}, values) then return end
    end
    return name
end

-- What the look left in the modules it styles: their fields that a look changes (state.modules lists them).
local function ModuleWear(state)
    local result, modules = {}, Suite.DB.suite.modules
    for id, entry in pairs(state.modules) do
        local values = {}
        for field in pairs(entry.values) do values[field] = modules[id] and Suite.CopyValue(modules[id][field]) end
        result[id] = values
    end
    return result
end

-- The Style dropdown and the cards both delegate to the same engine. The dropdown
-- keeps its normal history label, including when a legacy style has no Suite look.
function Looks.Apply(skin, key)
    local shared = Suite.SuiteLooks.indexes[key]
    if AlreadyApplied(skin, key) then
        if memory then
            local state = Memory(skin)
            state.preferred, state.checked = key, P.dataRevision
        end
        return true
    end
    local state = Memory(skin)
    if shared then RememberModules(state, key) end
    local ok = skin.Theme.ApplyLook(key)
    if ok then
        local wear = Capture(skin)
        wear.modules = shared and ModuleWear(state) or {}
        state.named[key], state.preferred, state.checked = wear, key, nil
    end
    return ok
end

local function Write(label, _, key)
    local skin = Store.Loaded()
    if not skin or P.Combat() then return false end
    local state = Memory(skin)
    if Selected(skin, state) == key then return true end
    local ok = P.SkinPageKit.Change(skin, label, "look", function()
        if key == CURRENT then return Restore(skin, state) end
        return Looks.Apply(skin, key)
    end)
    return ok ~= false
end

-- The engine snapshot starts on opening the page, even before the first card click.
-- An undo can also select an earlier card than the one the shared page last wrote.
local function BindCards(page)
    local refresh = page.Refresh
    function page:Refresh(force)
        refresh(self, force)
        if not self.built or not self.cardWidth or not self.frame:IsVisible() then return end
        local skin = Store.Loaded()
        local state = Memory(skin)
        local selected, colors = Selected(skin, state), P.T.colors
        for _, button in ipairs(self.cards) do
            local card = button.card
            if card.key == CURRENT and not button.skinBound then
                button:SetScript("OnClick", function()
                    local label = Tr("%s, Look: %s"):format(Tr("Skinning"), Tr(card.name))
                    if Write(label, nil, CURRENT) then self:Refresh(true) end
                end)
                button.skinBound = true
            end
            local active = card.key == selected
            button.selected = active
            P.T.ApplyBackdrop(button, active and colors.header or colors.panel, (active or button.hover) and colors.accent or colors.borderSoft)
            local note = active and "Selected" or card.key == CURRENT and "As it was before" or card.note or ""
            P.SetTranslatedText(button.note, Tr(note))
            local color = active and colors.accent or colors.muted
            button.note:SetTextColor(color[1], color[2], color[3], 1)
        end
    end
end

local ITEMS = {
    { 135274, "Iron Blade", "12 g", 0.12, 1, 0 },
    { 133770, "Old Cape", "3 g", 0, 0.55, 1 },
    { 132679, "Silk Robe", "85 g", 0.76, 0.28, 1 },
    { 134952, "Oak Shield", "7 g", 1, 1, 1 },
    { 133345, "Rune Ring", "41 g", 0, 0.55, 1 },
}
local function Box(parent, x, y, width, height, color)
    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    texture:SetSize(width, height)
    texture:SetColorTexture(unpack(color))
    return texture
end

local function Caption(parent, text, x, y, width, color)
    local label = P.T.Font(parent, "GameFontHighlightSmall", "", color)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    label:SetWidth(width)
    label:SetWordWrap(false)
    P.SetTranslatedText(label, Tr(text))
    return label
end

local function Stone(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture("Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\PreviewBackgrounds\\dark_stone.blp")
    bg:SetVertexColor(.65, .65, .65)
end

local function Plate(parent, x, y, w, h, fill, border, geometry, opacity)
    local painter = Store.Loaded().Geometry
    local shape = painter.Resolve({ shape = geometry.family, radius = geometry.radius, border = geometry.border })
    local function Layer(asset, color, level, alpha)
        local texture = parent:CreateTexture(nil, "ARTWORK", nil, level)
        texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        texture:SetSize(w, h)
        painter.ConfigureShape(texture, asset, shape)
        texture:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * (alpha or 1))
    end
    Layer(shape.fill, fill, -3, opacity)
    if shape.edge then Layer(shape.edge, border, -2) end
end

local function ScalePicture(frame, width, height)
    if frame.window then frame.window:SetScale(math.max(0.1, math.min(1, width / 224, (height or frame:GetHeight()) / 142))) end
end

local function Picture(frame, profile)
    local theme, geometry = profile.theme, profile.geometry
    local colors = theme.colors
    local panel = CreateFrame("Frame", nil, frame)
    panel:SetSize(220, 138)
    panel:SetPoint("CENTER")
    Plate(panel, 0, 0, 220, 138, colors.background, colors.border, geometry, theme.shellOpacity)
    Box(panel, 1, 27, 218, 1, colors.border)
    local accent = colors.accent
    local bright = accent and (0.2126 * accent[1] + 0.7152 * accent[2] + 0.0722 * accent[3]) >= 0.12
    Box(panel, 0, 0, 220, 3, bright and accent or colors.rim or colors.border)
    Caption(panel, "Character", 8, 8, 204, colors.title)
    Caption(panel, "x", 200, 8, 14, colors.accent)
    for index = 1, 4 do
        local item = ITEMS[index]
        local x, y = 10 + ((index - 1) % 2) * 102, 35 + math.floor((index - 1) / 2) * 37
        Plate(panel, x, y, 98, 33, colors.surface, colors.rim, geometry, theme.panelOpacity)
        local icon = Box(panel, x + 4, y + 4, 25, 25, colors.iconBorder)
        icon:SetTexture(item[1])
        local label = Caption(panel, item[2], x + 32, y + 3, 64, colors.text)
        label:SetTextColor(item[4], item[5], item[6])
        label:SetJustifyH("LEFT")
        Caption(panel, item[3], x + 32, y + 17, 64, colors.muted):SetJustifyH("LEFT")
    end
    for i, text in ipairs({ "Stats", "Titles", "Sets" }) do
        local x = 10 + (i - 1) * 52
        Box(panel, x, 114, 49, 18, i == 1 and colors.accent or colors.buttonBorder)
        Box(panel, x + 1, 115, 47, 16, colors.buttonFill)
        Caption(panel, text, x, 116, 49, i == 1 and colors.accent or colors.text)
    end
    return panel
end

local function Paint(card, frame, values)
    local skin = Store.Loaded()
    local profile = Memory(skin).original
    if card.key ~= CURRENT then
        if not card.profile then
            card.profile = { theme = {}, geometry = {} }
            skin.Theme.StyleProfile(card.profile, values.look)
        end
        profile = card.profile
    end
    if frame.theme == profile.theme then return end
    if frame.window then frame.window:Hide()
    else
        Stone(frame)
        frame:HookScript("OnSizeChanged", ScalePicture)
    end
    frame.window, frame.theme = Picture(frame, profile), profile.theme
    ScalePicture(frame, frame:GetWidth())
end

-- A merchant sample inside the existing window. Its shell, title actions, materials, fonts,
-- opening animation, zoom, sample menu and selection all belong to the normal preview.
local function Link(preview, button, id)
    button:SetScript("OnClick", function()
        local open = preview.links[preview.handles[id] or preview.handles.close]
        if open and not P.Combat() then open() end
    end)
end

local function Tag(preview, parent, text, id, point, relative, x, y)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    P.T.ApplyBackdrop(button, P.T.colors.panel, P.T.colors.border)
    local label = P.T.Font(button, "GameFontHighlightSmall", text, P.T.colors.title)
    label:SetPoint("CENTER")
    button:SetSize(math.ceil(label:GetStringWidth()) + 16, 20)
    button:SetPoint(point, parent, relative, x, y)
    Link(preview, button, id)
    return button
end

local function Merchant(preview, skin)
    local panel = CreateFrame("Frame", nil, preview.shell)
    panel:SetPoint("TOPLEFT", preview.shell, "TOPLEFT", 0, -36)
    panel:SetPoint("BOTTOMRIGHT", preview.shell, "BOTTOMRIGHT")
    local items = { 1, 2, 3, 4, 5, 1, 2, 3, 4, 5 }
    for i, index in ipairs(items) do
        local item = ITEMS[index]
        local row = preview.Box(panel, 0, 0, 160, 58, "card")
        row:ClearAllPoints()
        local left = i % 2 == 1
        local y = -8 - math.floor((i - 1) / 2) * 65
        row:SetPoint("TOPLEFT", panel, left and "TOPLEFT" or "TOP", left and 12 or 4, y)
        row:SetPoint("TOPRIGHT", panel, left and "TOP" or "TOPRIGHT", left and -4 or -12, y)
        Link(preview, row, "nav")
        local icon = CreateFrame("Button", nil, row)
        icon:SetPoint("LEFT", row, "LEFT", 6, 0)
        icon:SetSize(46, 46)
        local texture = icon:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        texture:SetTexture(item[1])
        local border = icon:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints()
        border:SetColorTexture(1, 1, 1, 1)
        border:SetVertexColor(item[4], item[5], item[6])
        if skin.IconSkin then skin.IconSkin.Apply(icon, preview, { icon = texture, nativeBorder = border })
        else border:Hide() end
        Link(preview, icon, "item")
        local name = Caption(row, item[2], 61, 11, 92, P.T.colors.text)
        name:SetJustifyH("LEFT")
        name:SetTextColor(item[4], item[5], item[6])
        preview.Label(row, item[3], 61, -32, 4, "muted")
    end
    for i, text in ipairs({ "Stats", "Titles", "Sets" }) do
        local button = preview.Box(panel, 12 + (i - 1) * 78, -338, 72, 24, i == 1 and "buttonPrimary" or "button")
        preview.Label(button, text, 4, -5, 4, i == 1 and "accent" or "text"):SetJustifyH("CENTER")
        Link(preview, button, "hoverSample")
    end
    panel.title = Tag(preview, panel, "Title", "actionClose", "BOTTOMLEFT", "TOPLEFT", 0, 43)
    panel.rows = Tag(preview, panel, "Rows", "nav", "RIGHT", "TOPLEFT", -8, -50)
    panel.window = Tag(preview, panel, "Window", "shell", "LEFT", "RIGHT", 8, 52)
    panel.tabs = Tag(preview, panel, "Tabs", "hoverSample", "RIGHT", "BOTTOMLEFT", -8, 23)
    return panel
end

function Looks.MerchantState(preview, merchant)
    if preview.merchant then preview.merchant:Hide() end
    for _, record in ipairs(preview.captions) do
        record.cell:SetShown(not merchant or record.kind == "close")
    end
    preview.toolbar:Refresh()
end

function Looks.LayoutMerchant(preview, width)
    local skin = Store.Loaded()
    if not preview.merchant then preview.merchant = Merchant(preview, skin) end
    local shell = preview.shell
    local w = math.min(408, width - 140)
    preview.shellHeight, preview.shellWidth = 414, w
    shell:ClearAllPoints()
    shell:SetPoint("TOP", preview.canvas, "TOP", 0, -46)
    shell:SetSize(w, 414)
    preview.merchant:Show()
    preview.panel:Hide()
end

local function Chip(name, path, yes, no)
    -- Opening Looks need not construct the entire editor store. The existing row owns each write.
    local key = "skin:" .. path
    local group, field = path:match("^(%w+)%.(%w+)$")
    return { name = name, key = key, available = function()
            return path ~= "skins.damageMeter" or not P.S.OwnsBlizzardSurface("damageMeter")
        end,
        get = function()
            local skin = Store.Loaded()
            if path == "enabled.windows" then return skin.DB.blizzardWindowsEnabled ~= false end
            -- Reduced motion stops every fade: the chip shows that, not the saved mode.
            if path == "theme.windowAnimations" then
                return skin.DB.theme.reduceMotion ~= true and skin.Theme.GetWindowAnimationMode() ~= "off"
            end
            return skin.DB[group][field] == (yes or true)
        end,
        blocked = path == "theme.windowAnimations" and function()
            return Store.Loaded().DB.theme.reduceMotion == true and "Disabled while Reduced motion is on." or nil
        end or nil,
        set = function(on)
            local row = Store.Row(key)
            if not row or row.unavailable and row.unavailable() then return end
            if yes then row.set(on and yes or no) else row.set(on) end
        end }
end

-- Tooltips take the look through their own module switch ("Suite tooltip look"), the Tooltips page's master.
local TOOLTIPS = { name = "Tooltips",
    available = function() return P.Available("tooltipAppearance") == true end,
    get = function() return P.Get("tooltipAppearance", "enabled") == true end,
    set = function(on) P.Set("tooltipAppearance", "enabled", on) end }

local function Spec(skin, ui)
    local cards, present = {}, {}
    for _, key in ipairs(skin.LookOrder) do present[key] = true end
    for _, key in ipairs(ORDER) do
        if present[key] then
            cards[#cards + 1] = { key = key, name = skin.LookPresets[key].label, note = key == "classColor" and "Your class color" or nil }
        end
    end
    return { id = "skinning", page = "suite_skin", scope = "Skinning", columns = 2,
        title = "Pick a look for all windows", caption = "Character, bags, merchant, map and the windows of your addons.",
        looks = cards, paint = Paint,
        keys = function() return { "look" } end,
        values = function(key) return { look = key } end,
        get = function() return Selected(skin, Memory(skin)) end,
        write = Write,
        rows = {
            { kind = "chips", title = "What gets this look?", items = {
                Chip("Blizzard's windows", "enabled.windows"), Chip("My addons", "addonSkins.enabled"), TOOLTIPS,
                Chip("Micro menu", "skins.microMenu"), Chip("Damage meter", "skins.damageMeter") } },
            -- The link to STYLE > Shapes paints its family through the row's mark (Pages/Shapes/Shapes.lua).
            { kind = "chips", title = "Shape", mark = P.ShapesLinkMark, items = {
                Chip("Round all windows", "geometry.roundWindows"), Chip("Fade in windows", "theme.windowAnimations", "subtle", "off"),
                Chip("Quality color on item icons", "theme.iconBorderStyle", "quality", "theme"), P.ShapesLink } },
            -- Own shapes for the Suite's windows and its buttons (STYLE > Shapes lists both and sends them here).
            P.ShapeRow("windows"), P.ShapeRow("controls"),
        },
        wide = { fixed = true, title = "Change the style myself", caption = "colors, corners, buttons, fonts, icons",
            click = function() Looks.Choose(ui, "style") end } }
end

local tab = "looks"

function Looks.HomesTab()
    return tab == "looks" and "looks" or "details"
end

-- Mount the preview before the first shell layout, without building detail rows behind Looks.
function Looks.Prepare(ui)
    local paint = ui.Paint
    function ui:Paint(...)
        if tab ~= "looks" then return paint(self, ...) end
        self.elementPanel:Hide()
        self.inspector:Hide()
    end
end

function Looks.Show(ui, value)
    tab = value
    if ui.skinTabs then ui.skinTabs:SetValue(value) end
    if ui.skinLooks then
        local active = value == "looks"
        ui.skinLooks:SetActive(active)
        local preview = ui.skinPreview
        if preview and preview.looksActive ~= active then
            preview.looksActive, preview.laidOutWidth = active, nil
            preview.animate:SetShown(active)
            preview.snap:SetShown(active)
            preview.Layout()
        end
    end
end

function Looks.Choose(ui, value)
    if P.Combat() then return end
    local mod = ui.mod
    if mod.overlay.IsOpen() then mod.overlay.Close() end
    if value == "looks" then
        if ui.skinLooks.active then return end
        mod.nav.SelectPart("skin", { kind = "style" })
        Looks.Show(ui, value)
    else
        mod.nav.SelectPart("skin", { kind = value })
    end
end

function Looks.Tabs(head, ui, width)
    local values = { { value = "looks", text = Tr("Looks") }, { value = "style", text = Tr("Style") },
        { value = "windows", text = Tr("Blizzard windows") }, { value = "addons", text = Tr("Addons") } }
    local bar = P.W.Segment(head, "", values, math.min(464, width - 122), { compact = true })
    bar:ClearAllPoints()
    bar:SetPoint("LEFT", head, "TOPLEFT", 16, -27)
    local function Current() return tab end
    local pick = P.EditorNav.Tabs(ui.ctx, Current, function(value) Looks.Choose(ui, value) end, values)
    P.M.BindSegment(ui.ctx, bar, Current, pick,
        P.Meta("suite_skin", "skinning", "view.scope", "ephemeral"))
    ui.skinTabs = bar
    bar:SetValue(tab)
end

function Looks.Attach(ctx, ui, skin)
    Memory(skin)
    local preview = ui.skinPreview
    if preview then
        Stone(preview.section)
        preview.column = ui.previewColumn
        local hint = P.Text(preview.section, "Click a part to change it", 16, 0, 300, P.T.colors.title, P.T.EditorRole("editorSection"))
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", preview.toolbar, "BOTTOMLEFT", 8, -4)
        hint:SetWordWrap(false)
        preview.looksHint = hint
        preview.snap = P.PreviewSnap.Button(preview.column)
        preview.snap:SetPoint("BOTTOMRIGHT", preview.column, "BOTTOMRIGHT", -8, 8)
        preview.animate = P.T.Button(preview.column, "Animate", 84, 24)
        preview.animate:SetPoint("RIGHT", preview.snap, "LEFT", -6, 0)
        P.HM.SkipHistoryCheckpoint(preview.animate)
        preview.animate:SetScript("OnClick", preview.ReplayWindow)
    end
    local page = P.LookPage.AttachShell(ui, Spec(skin, ui))
    ui.skinLooks = page
    BindCards(page)
    P.M.TrackRefresh(ctx, function() if page.active then page:Refresh() end end)
    Looks.Show(ui, tab)
end
