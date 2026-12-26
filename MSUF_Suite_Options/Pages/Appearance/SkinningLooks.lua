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
    -- An own style keeps the control shape of the look it came from: only another one counts as a hand edit.
    if theme.look == "custom" then theme.lookControlShape = db.theme.lookControlShape end
    theme.classColors = Suite.CopyValue(db.theme.classColors)
    local live = db.icons.microMenu
    local micro = { preset = live.preset }
    for _, key in ipairs(skin.MicroMenuLookKeys) do micro[key] = live[key] end
    -- The own colors under a Class color switch are no part of what a card shows, but a picked palette overwrites them.
    return { theme = theme, geometry = Fields(db.geometry, preset.geometry), micro = micro,
        ownColors = Suite.CopyValue(db.theme.classColorBase) }
end

-- The epoch tells a profile made anew under an old name from the one the page saw; undo keeps it.
local function Memory(skin)
    local profile, name = Suite.Database.GetActiveProfileName(), skin.Database.GetActiveProfileName()
    local epoch = skin.Database.GetHistoryEpoch()
    if not memory or profile ~= memory.profile or name ~= memory.name or epoch ~= memory.epoch then
        memory = { profile = profile, name = name, epoch = epoch,
            original = Capture(skin), modules = {}, originalKept = Suite.DB.suite.keptLooks,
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
-- A named pick settles every supported module now, including ones that are
-- off. Suite.ApplyGlobalLook distinguishes false (replace) from nil (defer).
local function RememberModules(state, key, keep)
    local db, looks = Suite.DB.suite, Suite.SuiteLooks
    for _, id in ipairs(Suite.SuiteOrder) do
        local config = P.S.Config(id)
        if config and looks.Supports(id) then
            if keep ~= true and keep[id] == nil then keep[id] = false end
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

local function Restore(skin, state, keep)
    local db, saved = Suite.DB.suite, state.original
    local decisions = Suite.CopyValue(state.originalKept or {})
    for id, choice in pairs(keep or {}) do decisions[id] = choice end
    state.preferred, state.kept = nil, {}
    db.globalLook = state.globalLook
    for id, entry in pairs(state.modules) do
        local config = db.modules[id]
        local kept = keep and keep[id]
        if kept then
            state.kept[id] = { look = state.globalLook, values = Fields(config, entry.values) }
        end
        if db.moduleLooks then db.moduleLooks[id] = (state.kept[id] or entry).look end
        if not kept and config and not Matches(config, entry.values) then
            for field, value in pairs(entry.values) do config[field] = value end
            if config.enabled then P.S.Apply(id) end
        end
    end
    db.keptLooks = Suite.SuiteLooks.KeptStyles(db, decisions)
    if not state.hadRecords and db.moduleLooks and not next(db.moduleLooks) then db.moduleLooks = nil end
    for field, value in pairs(saved.theme) do skin.DB.theme[field] = Suite.CopyValue(value) end
    skin.DB.theme.lookControlShape = saved.theme.lookControlShape
    skin.DB.theme.classColorBase = Suite.CopyValue(saved.ownColors)
    for field, value in pairs(saved.geometry) do skin.DB.geometry[field] = value end
    for field, value in pairs(saved.micro) do skin.DB.icons.microMenu[field] = value end
    Suite.Registry.NotifyListeners("look", db.globalLook)
    skin.Registry.QueueRefresh()
    skin.Registry.NotifyListeners("theme", "look")
    return true
end

-- The same field must be personal AND about to change. A module picker
-- can style just the buttons while the global look also tints bar backgrounds.
-- Setup can supply its own colours even when it names a global palette.
local function Individual(id, config, db, incoming)
    -- An inactive module may still wear the last palette it adopted. That
    -- alone is not a custom style, and it should follow this pick normally.
    local looks = Suite.SuiteLooks
    local active = not config.enabled and db.moduleLooks and db.moduleLooks[id] or db.globalLook
    local inherited = setmetatable({}, { __index = config })
    local shared = looks.indexes[active]
    if shared and not looks.ApplyToConfig(id, inherited, active) then return false end
    -- HUD setups can start in Custom. The same source can hide edits
    -- to individual colors, so always offer that source before replacing it.
    local look = P.catalog[id].look
    if look.skinSource and config[look.key] == look.custom then return true end
    local defaults, _, _, installed = Suite.Presets.PageDefaults()
    local baseline = (not shared or active == installed) and defaults[id]
    for field, value in pairs(incoming or inherited) do
        local current = config[field]
        if current ~= value and (not shared or current ~= inherited[field]) and (not baseline or current ~= baseline[field]) then
            return true
        end
    end
    return false
end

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
    for _, id in ipairs(Suite.SuiteOrder) do
        local config = db.modules[id]
        if looks.Supports(id) then
            if not config or not db.moduleLooks or db.moduleLooks[id] ~= key then return false end
            if looks.ApplyToConfig(id, setmetatable({}, { __index = config }), key) then return false end
        end
    end
    return true
end

local function Selected(skin, state)
    if Wears(skin, state.original) and Suite.DB.suite.globalLook == state.globalLook then
        local db = Suite.DB.suite
        local same = true
        for id, entry in pairs(state.modules) do
            entry = state.kept and state.kept[id] or entry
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

-- Show saved exceptions on every named pick, even if they are the only
-- choices or the new palette temporarily matches one of them.
local function Conflicts(skin, key)
    local db, looks = Suite.DB.suite, Suite.SuiteLooks
    local restoring = key == CURRENT
    if not restoring and not looks.indexes[key] then return end
    local saved = restoring and Memory(skin).modules
    local known = looks.KeptStyles(db, db.keptLooks)
    local rows, keep = {}, {}
    for _, id in ipairs(Suite.SuiteOrder) do
        local config = db.modules[id]
        if config and looks.Supports(id) then
            local incoming
            if restoring then
                if saved[id] and not Matches(config, saved[id].values) then incoming = saved[id].values end
            else
                local probe = setmetatable({}, { __index = config })
                if looks.ApplyToConfig(id, probe, key) then incoming = probe end
            end
            local retained = known and known[id]
            local ask = not retained and incoming and Individual(id, config, db, incoming)
            if ask or retained then keep[id] = true end
            if ask or retained and (not restoring or incoming) then
                local spec = P.catalog[id]
                local field = spec.look.key
                local choices = field and spec.rules[field] and spec.rules[field].choices
                local name = choices and choices[config[field]] or "Custom"
                rows[#rows + 1] = { id = id, label = Tr(spec.title) .. " (" .. Tr(name) .. ")" }
            end
        end
    end
    return rows, keep
end

-- A checkbox updates only this draft. Closing the list discards it. Keep the
-- decision outside history so Cancel and a stale choice have no side effects.
function Looks.Pick(skin, key, owner, commit, selected)
    if P.Combat() then return false end
    local rows, keep = Conflicts(skin, key)
    if not rows or #rows == 0 then
        if selected and (key == CURRENT or AlreadyApplied(skin, key)) then return true end
        return commit(keep and next(keep) and keep or nil)
    end
    local guard, profile, revision = P.ProfileGuard(), skin.DB, P.dataRevision
    local count = 0
    local function Apply()
        if not guard or not guard() or profile ~= skin.DB or revision ~= P.dataRevision then return end
        guard = nil
        commit(keep)
    end
    P.AnchoredContextMenu(owner or Looks.frame, function(_, menu)
        menu:CreateTitle(Tr(key == CURRENT and "Current look" or skin.LookPresets[key].label))
        menu:CreateTitle(Tr("Choose looks to replace"))
        menu:CreateCheckbox(Tr("Replace all"), function() return count == #rows end, function()
            count = count == #rows and 0 or #rows
            for _, row in ipairs(rows) do keep[row.id] = count == 0 end
        end)
        for _, row in ipairs(rows) do
            local id = row.id
            menu:CreateCheckbox(row.label, function() return not keep[id] end, function()
                count = count + (keep[id] and 1 or -1)
                keep[id] = not keep[id]
            end)
        end
        menu:CreateDivider()
        menu:CreateButton(count == 0 and Tr("Apply and keep mine") or Tr("Apply and replace (%d)"):format(count), Apply)
        menu:CreateButton(Tr("Cancel"), function() guard = nil end)
    end, true)
    return false
end

-- The Style dropdown and the cards both delegate to the same engine. The dropdown
-- keeps its normal history label, including when a legacy style has no Suite look.
function Looks.Apply(skin, key, keep)
    local shared = Suite.SuiteLooks.indexes[key]
    if not keep and AlreadyApplied(skin, key) then
        if memory then
            local state = Memory(skin)
            state.preferred, state.checked = key, P.dataRevision
        end
        return true
    end
    local state = Memory(skin)
    if shared then
        keep = keep or {}
        RememberModules(state, key, keep)
    end
    local ok = skin.Theme.ApplyLook(key, keep)
    if ok then
        local wear = Capture(skin)
        wear.modules = shared and ModuleWear(state) or {}
        state.named[key], state.preferred, state.checked = wear, key, nil
    end
    return ok
end

-- Reset uses the dropdown's initial "keep mine" choice inside the current history step.
function Looks.Reset(skin, key)
    local _, keep = Conflicts(skin, key)
    return Looks.Apply(skin, key, keep and next(keep) and keep or nil)
end

local function Write(page, label, _, key)
    local skin = Store.Loaded()
    if not skin or P.Combat() then return false end
    local state = Memory(skin)
    local selected = Selected(skin, state) == key
    local owner
    for _, button in ipairs(page.cards or {}) do if button.card.key == key then owner = button break end end
    return Looks.Pick(skin, key, owner, function(keep)
        local ok = P.SkinPageKit.Change(skin, label, "look", function()
            if key == CURRENT then return Restore(skin, state, keep) end
            return Looks.Apply(skin, key, keep)
        end)
        if keep and ok ~= false then page:Refresh(true) end
        return ok ~= false
    end, selected)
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
        local db = Suite.DB.suite
        local review = db.keptLooks and db.globalLook == skin.DB.theme.look and db.globalLook
        for _, button in ipairs(self.cards) do
            local card = button.card
            if not button.skinBound then
                button:SetScript("OnClick", function()
                    if card.key ~= CURRENT and not button.selected then return P.LookPage.Apply(self, card.key) end
                    local label = Tr("%s, Look: %s"):format(Tr("Skinning"), Tr(card.name))
                    if Write(self, label, nil, card.key) then self:Refresh(true) end
                end)
                button.skinBound = true
            end
            local active = card.key == selected
            button.selected = active
            P.T.ApplyBackdrop(button, active and colors.header or colors.panel, (active or button.hover) and colors.accent or colors.borderSoft)
            local note = active and "Selected" or card.key == CURRENT and "As it was before" or card.note or ""
            if card.key == review then note = "Review" end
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

-- The picture's next texture or label: every paint draws them in one order, so a later one takes the first
-- one's again. A parent without a list (a merchant row) is drawn once.
local function Next(parent, make, ...)
    local list = parent.drawn
    if not list then return make(parent, ...) end
    list.at = list.at + 1
    list[list.at] = list[list.at] or make(parent, ...)
    return list[list.at]
end

local function Box(parent, x, y, width, height, color)
    local texture = Next(parent, parent.CreateTexture, nil, "ARTWORK")
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    texture:SetSize(width, height)
    texture:SetColorTexture(unpack(color))
    return texture
end

local function Caption(parent, text, x, y, width, color)
    local label = Next(parent, P.T.Font, "GameFontHighlightSmall", "", color)
    label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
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
        local texture = Next(parent, parent.CreateTexture, nil, "ARTWORK", nil, level)
        texture:SetShown(asset ~= nil)
        if not asset then return end
        texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        texture:SetSize(w, h)
        painter.ConfigureShape(texture, asset, shape)
        texture:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * (alpha or 1))
    end
    Layer(shape.fill, fill, -3, opacity)
    Layer(shape.edge, border, -2)
end

local function ScalePicture(frame, width, height)
    if frame.window then frame.window:SetScale(math.max(0.1, math.min(1, width / 224, (height or frame:GetHeight()) / 142))) end
end

local function Picture(frame, profile)
    local theme, geometry = profile.theme, profile.geometry
    local colors = theme.colors
    local panel = frame.window
    if not panel then
        panel = CreateFrame("Frame", nil, frame)
        panel:SetSize(220, 138)
        panel:SetPoint("CENTER")
        panel.drawn = {}
    end
    panel.drawn.at = 0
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
    if not frame.window then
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
        write = function(...) return Write(ui.skinLooks, ...) end,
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
    tab, ui.skinTab = value, value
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
        local hint = P.T.Font(preview.section, "GameFontHighlight", "Click a part to change it", P.T.colors.title, P.T.EditorRole("editorSection", "card"))
        hint:SetPoint("TOPLEFT", preview.toolbar, "BOTTOMLEFT", 8, -4)
        hint:SetPoint("TOPRIGHT", preview.toolbar, "BOTTOMRIGHT", -8, -4)
        hint:SetJustifyH("LEFT")
        hint:SetJustifyV("TOP")
        hint:SetWordWrap(true)
        preview.looksHint = hint
        if P.T.TrackTabLayout then
            P.T.TrackTabLayout(preview.section, function(section)
                if preview.showMerchant and section:IsVisible() and not P.Combat() then preview.Layout() end
            end)
        end
        preview.snap = P.PreviewSnap.Button(preview.column)
        preview.snap:SetPoint("BOTTOMRIGHT", preview.column, "BOTTOMRIGHT", -8, 8)
        preview.animate = P.T.Button(preview.column, "Animate", 84, 24)
        preview.animate:SetPoint("RIGHT", preview.snap, "LEFT", -6, 0)
        P.HM.SkipHistoryCheckpoint(preview.animate)
        preview.animate:SetScript("OnClick", preview.ReplayWindow)
    end
    local page = P.LookPage.AttachShell(ui, Spec(skin, ui))
    ui.skinLooks = page
    Looks.frame = ui.previewColumn
    BindCards(page)
    P.M.TrackRefresh(ctx, function() if page.active then page:Refresh() end end)
    Looks.Show(ui, tab)
    ui.body:HookScript("OnShow", function()
        Looks.frame = ui.previewColumn
        if ui.skinTab == tab or P.Combat() then return end
        Looks.Show(ui, tab)
        ui.mod.adapter.OnScope()
        if tab ~= "looks" then ui:Layout() end
    end)
end
