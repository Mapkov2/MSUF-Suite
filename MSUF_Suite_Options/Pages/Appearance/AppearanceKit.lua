local _, P = ...
local Suite, M, W, Tr, HM = P.Suite, P.M, P.W, P.Tr, P.HM
local PAGE = "suite_skin"
local SearchRow, Button = P.SkinSearchRow, P.SkinSearchButton

-- The toolkit of the Skinning page's row declarations (Appearance.lua; the
-- editor collects them, SkinningStore.lua): the on-demand engine,
-- history-wrapped skin writes, row metadata and dropdown values; also the
-- section accordion (the Character page, the engine-less Skinning Basics)
-- and its reset to the factory profile.
local Kit = {}
P.SkinPageKit = Kit

function Kit.RefreshButton(ctx, header, skin)
    local button = Button(ctx, header, "Refresh Blizzard skins", 20, 0, 226, function()
        skin.Adapters.ApplyAll()
        skin.Typography.ApplyConfigured()
        skin.Registry.RefreshAll()
        if ctx.skinPreview then ctx.skinPreview.Paint() end
    end, function() return not P.Combat() end, P.Meta(PAGE, "skin", "maintenance.refresh", "action"), { height = 21 })
    if button then
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", header, "TOPRIGHT", -16, -5)
    end
end

-- The skin engine loads on demand (never in combat) the first time this page
-- is built.
local function LoadedEngine()
    local skin = _G.MapkoSkin
    if skin and skin.addonName == "MSUF_Suite_Skin" and skin.DB and skin.Theme then return skin end
end

local function Engine()
    local skin = LoadedEngine()
    if not skin and not P.Combat() then
        Suite.Skin.EnsureEngine()
        return LoadedEngine()
    end
    return skin
end

-- Keep the registry row's identity even when its engine history key uses an older name.
local writing
local function TrackSetting(row, path)
    if not row.get or not row.set then return end
    local entry = { get = row.get, set = row.set, path = path }
    row.set = function(...)
        local previous = writing
        writing = entry
        local result, reason = entry.set(...)
        writing = previous
        return result, reason
    end
end

-- Every skin write is one MSUF history entry; the page repaints afterwards.
local function Change(skin, label, key, fn, tracked)
    if P.Combat() or not skin then return false end
    local reason
    local result = P.WithHistory(label, "suite:skin." .. key, function()
        local entry = tracked or writing
        local a, b, c, d
        if entry then a, b, c, d = entry.get() end
        local ok, message = fn()
        if entry and ok ~= false then
            local x, y, z, w = entry.get()
            if a ~= x or b ~= y or c ~= z or d ~= w then
                local edited = skin.DB.menuEdits or {}
                skin.DB.menuEdits, edited[entry.path] = edited, true
            end
        end
        reason = message
        return ok
    end)
    -- A batch (the editor's Reset) repaints once when it ends.
    if not Kit.batch then P.Refresh() end
    return result, reason
end

-- A choice made in a follow-up menu still belongs to the original dropdown.
function Kit.PendingChange(skin, label, key, fn)
    local entry = writing
    return function(keep)
        return Change(skin, label, key, function() return fn(keep) end, entry)
    end
end

local tooltipSections = { tooltips = true, tooltip_builder = true, tooltip_layout = true, unit_tooltips = true }
local function PageForSection(section)
    return tooltipSections[section] and "suite_tooltips" or PAGE
end

local function Meta(key, section)
    local page = PageForSection(section)
    local meta = P.Meta(page, "skin", key, "setting", "suite_skin_" .. section)
    meta.pageKey = page
    return meta
end

Kit.GripLabels = {
    automatic = "Automatic",
    classic = "Classic stripes",
    angles = "Character angles",
    diagonals = "Thin diagonals",
}

function Kit.SetGripStyle(skin, style)
    return Change(skin, "Resize grip style", "windowControls.gripStyle",
        function() return skin.WindowControlChrome.SetGripStyle(style) end)
end

local CHOICE_LABELS = {
    VERTICAL = "Vertical", HORIZONTAL = "Horizontal",
    RIGHT_DOWN = "Right, then down", LEFT_DOWN = "Left, then down",
    RIGHT_UP = "Right, then up", LEFT_UP = "Left, then up",
    plusMinus = "+ / -", softFill = "Soft fill", solidFill = "Solid fill",
    iconOnly = "Icon only", off = "Off", bare = "Bare", native = "Blizzard",
    blizzardIcons = "Blizzard icons", blizzard = "Full Blizzard",
    global = "Use global shape", owned = "Suite bar",
    quality = "Item quality", theme = "Skin color", monochrome = "Monochrome",
    friz = "Friz Quadrata", horizontal = "Horizontal", vertical = "Vertical",
    modern = "Modern", forever = "MSUF Forever", list = "List", classic = "Classic",
    always = "Always", combat = "In combat", outOfCombat = "Out of combat",
    mouseover = "On mouseover", never = "Never",
    continuous = "Continuous", line = "Line",
}

-- Dropdown values; unknown camelCase values read as words ("outOfCombat" ->
-- "Out Of Combat").
local function Values(list, labels)
    local result = {}
    for _, value in ipairs(list or {}) do
        local text = labels and labels[value] or CHOICE_LABELS[value] or tostring(value)
        if type(value) == "string" and text == value then
            text = text:gsub("(%l)(%u)", "%1 %2"):gsub("^%l", string.upper)
        end
        result[#result + 1] = { value = value, text = Tr(text) }
    end
    return result
end

-- Rebuild on dropdown open so late SharedMedia registrations are available.
function Kit.SolidTextureValues(skin, selection)
    local selected = selection or skin.DB.theme.solidTexture or ""
    local media = skin.SharedMedia.library
    local items, found = { { value = "", text = Tr("None"), texturePath = "texture" } }, selected == ""
    for _, kind in ipairs({ "background", "statusbar" }) do
        local suffix = kind == "background" and Tr("Background") or Tr("Bar")
        for _, name in ipairs(media and media:List(kind) or {}) do
            local asset = media:Fetch(kind, name, true)
            if asset and asset ~= "" then
                local key = kind .. ":" .. name
                items[#items + 1] = {
                    value = key, text = name .. "  ·  " .. suffix, translate = false,
                    texture = asset, texturePreview = asset, previewKind = "statusbar",
                }
                if selected == key then found = true end
            end
        end
    end
    if not found then
        local name = selected:match("^[^:]+:(.+)$") or selected
        items[#items + 1] = P.TextureSelection(selected, name)
    end
    return items
end

-- The Skinning values a collapsed section shows, most important first.
P.RegisterSummary("skin", "theme.look theme.gradient geometry.family geometry.controlShape"
    .. " icons.windowActions.style theme.iconBorderStyle font.enabled font.face icons.microMenu.preset"
    .. " icons.microMenu.scale")

local function Row(kind, label, key, section, get, set, values, min, max, step)
    local row = Meta(key, section)
    row.summary = P.SummaryPriority("skin", key)
    row.searchLabel = label
    row.id, row.kind, row.label, row.get, row.set = key, kind, Tr(label), get, set
    TrackSetting(row, key)
    if kind == "dropdown" then
        row.values = values
    elseif kind == "slider" then
        row.min, row.max, row.step = min, max, P.SliderStep(min, max, nil, step)
        row.roundStep = row.step >= 1
    end
    return row
end

function Kit.AddWindowAnimationRow(shape, skin)
    local label, key = "Window animations", "theme.windowAnimations"
    local row = Row("dropdown", label, key, "shape", skin.Theme.GetWindowAnimationMode,
        function(value) Change(skin, label, key,
            function() return skin.Theme.SetAppearance("windowAnimations", value) end) end,
        Values(skin.WindowAnimationModes, { subtle = "Subtle", extended = "Extended" }))
    row.tooltip = Tr("Subtle fades supported windows in. Extended uses a longer fade.")
    row.unavailable = function()
        if skin.DB.theme.reduceMotion == true then return Tr("Disabled while Reduced motion is on.") end
    end
    shape[#shape + 1] = row
end

function Kit.AddScrollRows(shape, skin)
    local modes = {
        { value = "native", text = Tr("Default") },
        { value = "smooth", text = Tr("Smooth scrolling") },
        { value = "adaptive", text = Tr("Adaptive") },
    }
    shape[#shape + 1] = Row("dropdown", "Scroll behavior", "theme.smoothScrolling", "shape",
        skin.Theme.GetScrollBehavior,
        function(value) Change(skin, "Scroll behavior", "theme.smoothScrolling",
            function() return skin.Theme.SetScrollBehavior(value) end) end, modes)
    shape[#shape + 1] = Row("toggle", "Bounce at list edges", "theme.scrollEdgeBounce", "shape",
        function() return skin.DB.theme.scrollEdgeBounce ~= false end,
        function(value) Change(skin, "Bounce at list edges", "theme.scrollEdgeBounce",
            function() return skin.Theme.SetAppearance("scrollEdgeBounce", value) end) end)
    shape[#shape].unavailable = function()
        if skin.Theme.GetScrollBehavior() ~= "adaptive" then return Tr("Requires adaptive scrolling.") end
    end
end

function Kit.WindowArtField(path)
    local field = path:match("^theme%.art(%u%w*)$")
    if not field or field == "Window" then return end
    return field:sub(1,1):lower() .. field:sub(2)
end

local function SkinDefault(defaults, id)
    local field = Kit.WindowArtField(id)
    if field then return Engine().ArtworkDefaults[field] end
    if id == "theme.menuAnimations" or id == "theme.dropdownDimming"
        or id == "theme.windowFocusDimming" or id == "theme.smoothScrolling" or id == "theme.scrollEdgeBounce" then return true end
    if id == "theme.reduceMotion" then return false end
    -- The factory profile may leave these two unset; their rows then read this.
    if id == "theme.windowAnimations" then
        return defaults.theme.windowAnimations or defaults.theme.menuAnimations == false and "off" or "subtle"
    end
    if id == "theme.readableValues" then return defaults.theme.readableValues == true end
    if id == "suiteEnabled" then return true end
    if id == "enabled.windows" then return defaults.blizzardWindowsEnabled ~= false end
    if id == "font.face" then return defaults.typography.face end
    if id:sub(1, 5) == "font." then id = "typography." .. id:sub(6) end
    if id:sub(1, 10) == "character." then id = "characterDetails." .. id:sub(11) end
    if id:sub(1, 6) == "color." then id = "theme.colors." .. id:sub(7) end
    if id:sub(1, 9) == "coverage." then id = "skinCategories." .. id:sub(10) end
    local value = defaults
    for part in id:gmatch("[^.]+") do
        if type(value) ~= "table" then return nil end
        value = value[part]
    end
    return value
end

local function ResetSkinSection(skin, id, rows, contextRows)
    if P.Combat() or not skin then return false end
    local artWindow = skin.DB.theme.artWindow
    local defaults = skin.Database.CreateFactoryProfile()
    if type(defaults) ~= "table" then return false end
    local seen, changes = {}, {}
    for _, list in ipairs({ rows or {}, contextRows or {} }) do
        for _, row in ipairs(list) do
            if not seen[row.id] then
                seen[row.id] = true
                local value = SkinDefault(defaults, row.id)
                -- Written straight to the profile here: unset keeps following Menu animations.
                if row.id == "theme.windowAnimations" then value = defaults.theme.windowAnimations end
                if value ~= nil or row.id == "theme.windowAnimations" then
                    changes[#changes + 1] = { row = row, value = value }
                end
            end
        end
    end
    if id == "fonts" then
        changes[#changes + 1] = { row = { id = "typography.customPath" }, value = defaults.typography.customPath }
    end
    if #changes == 0 then return false end
    return Change(skin, "Reset section", "section." .. id, function()
        if id == "basic" then
            if not skin.Theme.ApplyLook(defaults.theme.look, true) then return false end
        elseif id == "micro" then
            if not skin.MicroMenuSkin.ApplyPreset(defaults.icons.microMenu.preset) then return false end
        elseif id == "fonts" then
            -- The font choice also lives in followMSUF and the Shared Media
            -- pick, which no row writes: the font owner sets the factory choice.
            if not skin.Typography.SetSelection(skin.Typography.SelectionOf(defaults.typography)) then
                return false
            end
        end
        for _, item in ipairs(changes) do
            local path = item.row.id
            local artKey = Kit.WindowArtField(path)
            if artKey then
                skin.Theme.SetWindowArtwork(artWindow, artKey, item.value)
            elseif path == "suiteEnabled" then
                Suite.Skin.SetEnabled(item.value == true)
            elseif path == "enabled.windows" then
                skin.Adapters.SetBlizzardWindowsEnabled(item.value)
            else
                if path == "theme.smoothScrolling" then skin.DB.theme.adaptiveScrolling = nil end
                if path:sub(1, 5) == "font." then path = "typography." .. path:sub(6) end
                if path:sub(1, 10) == "character." then path = "characterDetails." .. path:sub(11) end
                if path:sub(1, 6) == "color." then path = "theme.colors." .. path:sub(7) end
                if path:sub(1, 9) == "coverage." then path = "skinCategories." .. path:sub(10) end
                local parent, last = skin.DB, nil
                for part in path:gmatch("[^.]+") do
                    if last then parent = parent[last] end
                    last = part
                end
                if type(parent) == "table" and last then parent[last] = Suite.CopyValue(item.value) end
            end
        end
        if id == "addon_skins" then
            skin.DB.addonSkins.discovered, skin.DB.addonSkins.looks = {}, {}
        end
        skin.Typography.ApplyConfigured()
        skin.Adapters.ApplyAll()
        skin.Registry.RefreshAll()
        skin.Registry.NotifyListeners(id == "addon_skins" and "addonSkins" or "theme", "section-reset")
        return true
    end)
end

-- A row with `unavailable() -> reason | nil` stays visible but inert while it
-- answers a reason, and says that reason on hover.
local function GateRows(ctx, grid, rows)
    for _, row in ipairs(rows) do
        local widget, unavailable = row.unavailable and grid.controls[row.id], row.unavailable
        if widget then
            if W.SetControlDisabledReason then
                W.SetControlDisabledReason(widget, function()
                    local reason = unavailable()
                    return reason and Tr(reason)
                end)
            end
            M.TrackRefresh(ctx, function() W.SetControlEnabled(widget, unavailable() == nil) end)
        end
    end
end

function Kit.SettingsGrid(ctx, body, visibleRows, y, width)
    local grid = W.SettingsRows(ctx, body, {
        x = 16, y = y, width = width, columns = width >= 520 and 2 or 1, rows = visibleRows,
    })
    GateRows(ctx, grid, visibleRows)
    local entries = {}
    for _, row in ipairs(visibleRows) do
        local widget = grid.controls[row.id]
        if widget and row.outlineOverview then
            Suite.HostBridge.AttachOutlineOverview(M, widget, function() return row.outlineOverview end)
        end
        if widget and row.tooltip and M.AddTooltip then
            M.AddTooltip(widget, row.label, row.tooltip, { hook = true,
                enabled = function() return not row.unavailable or row.unavailable() == nil end })
        end
        entries[#entries + 1] = { widget = widget, meta = row,
            rule = { key = row.id, label = row.searchLabel }, label = row.label }
    end
    return grid.bottomY, entries
end

-- One accordion (the Character page's section): help, a settings grid of the
-- non-color rows, an optional `extra(body, y, width) -> y` builder, and the
-- color shortcut. A lazy host builds them when the accordion first opens
-- (P.LazySection); its summary and "..." are in the header at once. With
-- ctx.collect (the Skinning editor's store) it only hands over the rows.
local function Section(ctx, b, id, title, help, rows, open, extra, contextRows, route, reset)
    -- The Skinning editor (SkinningStore.lua) collects the rows: no widgets.
    if ctx.collect then return ctx.collect(id, rows, contextRows) end
    local sectionId = route and route.section or "suite_skin_" .. id
    if ctx.searchRows then
        local page = route and route.page or PageForSection(id)
        SearchRow(ctx, { kind = "section", label = Tr(title), searchLabel = title, pageKey = page }, sectionId, Tr(title), Tr(help))
        for _, row in ipairs(rows) do SearchRow(ctx, row, sectionId, Tr(title), Tr(help)) end
        for _, row in ipairs(contextRows or {}) do SearchRow(ctx, row, sectionId, Tr(title), Tr(help)) end
        if extra then extra(nil, 0, 720) end
        return
    end
    local visibleRows = {}
    for _, row in ipairs(rows) do
        if row.kind ~= "color" then visibleRows[#visibleRows + 1] = row end
    end
    local function Content(body)
        if route then Engine() end
        local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
        local y = -18
        if help then
            local hint = P.Description(body, help, 16, y, width, title)
            y = y - math.max(14, math.ceil(hint:GetStringHeight() or 14)) - 12
        end
        if #visibleRows > 0 then
            local entries
            y, entries = Kit.SettingsGrid(ctx, body, visibleRows, y, width)
            if not route then P.MenuWorkspace.Prepare(body, entries) end
        end
        if extra then y = extra(body, y, width) or y end
        P.AttachRowsSummary(ctx, body, visibleRows)
        local getEngine = tooltipSections[id] and Suite.TooltipAppearance.Engine or nil
        P.AttachSkinColors(body, title, contextRows or rows, getEngine)
        return y
    end
    return P.LazySection(b, sectionId, Tr(title), open, {
        content = Content,
        shell = id ~= "advanced" and function(body)
            P.AttachSectionReset(ctx, body, title, function()
                if reset then return reset() end
                return ResetSkinSection(Engine(), id, rows, contextRows)
            end)
        end or nil,
        summary = function(body) P.AttachRowsSummary(ctx, body, visibleRows) end,
        finish = function(body, y) P.FinishBody(b, body, y) end,
    })
end

local function SkinColorRow(skin, key, label)
    local row = Meta("color." .. key, "basic")
    row.id, row.kind, row.label = key, "color", Tr(label)
    row.get = function()
        local color = skin.Theme.GetColorTable(key)
        return color[1], color[2], color[3], color[4]
    end
    row.set = function(r, g, blue, alpha)
        Change(skin, label, "color." .. key,
            function() return skin.Theme.SetColor(key, r, g, blue, alpha) end)
    end
    TrackSetting(row, "color." .. key)
    return row
end

-- A row bound to skin.DB[path][key], written through `setter(key, value)`.
function Kit.GripRows(skin)
    local renderer, chrome = P.S.WindowGrip, skin.WindowControlChrome
    if not chrome or not chrome.SetGripStyle then return {} end
    return { Row("dropdown", "Resize grip style", "windowControls.gripStyle", "icons",
        function() return skin.DB.windowControls.gripStyle end,
        function(style) return Kit.SetGripStyle(skin, style) end,
        Values(renderer.Choices, Kit.GripLabels)) }
end

function Kit.ResetWindowButtons(skin)
    local ok = skin.WindowActionSkin.ResetRecommended()
    local chrome = skin.WindowControlChrome
    if ok and chrome and chrome.SetGripStyle then
        return chrome.SetGripStyle("automatic")
    end
    return ok
end

local function ConfigRow(skin, rows, section, label, path, key, kind, values, min, max, step, setter)
    local id = path .. "." .. key
    rows[#rows + 1] = Row(kind, label, id, section,
        function() return skin.DB[path][key] end,
        function(value) Change(skin, label, id, function() return setter(key, value) end) end,
        kind == "dropdown" and Values(values) or nil, min, max, step)
end

function Kit.AddDropdownRows(rows, skin)
    local function Choice(label, key, names)
        ConfigRow(skin, rows, "shape", label, "theme", key, "dropdown", nil, nil, nil, nil, skin.Theme.SetAppearance)
        local row = rows[#rows]
        row.values = Values(skin.DropdownOptions[key], names)
        return row
    end
    local function Strength(label, key, step)
        ConfigRow(skin, rows, "shape", label, "theme", key, "slider", nil, 0, 1, step, skin.Theme.SetAppearance)
        return rows[#rows]
    end
    local function NeedsGlass()
        if skin.DB.theme.dropdownStyle ~= "glass" then return Tr("Dropdown style") .. "  ·  " .. Tr("Glass") end
    end
    -- The saved "square" style is the original solid fill. The corner override is independent.
    Choice("Dropdown style", "dropdownStyle", { theme = "Theme", square = "Solid fill" })
    Choice("Corner radius", "dropdownRadius", { [-1] = "Default", [0] = "Square corners" })
    Choice("Border thickness", "dropdownBorder", { [-1] = "Default", [0] = "None" })
    Strength("Dropdown opacity", "dropdownOpacity", .05)
    Strength("Glass strength", "dropdownGlassStrength", .05).unavailable = NeedsGlass
    Choice("Gradient direction", "dropdownDirection").unavailable = NeedsGlass
    ConfigRow(skin, rows, "shape", "Background texture", "theme", "dropdownTexture", "dropdown", nil,
        nil, nil, nil, skin.Theme.SetAppearance)
    rows[#rows].values = function() return Kit.SolidTextureValues(skin, skin.DB.theme.dropdownTexture) end
    Strength("Texture opacity", "dropdownTextureOpacity", .01).unavailable = function()
        if skin.DB.theme.dropdownTexture == "" then return Tr("Choose a background texture first.") end
    end
    Choice("Color source", "dropdownColorSource", { popup = "Popup", dropdown = "Custom color" })
end

local MATERIAL_SPECS = {
    { "Solid backgrounds", "solidSurfaces", "toggle" },
    { "Background texture", "solidTexture", "dropdown" },
    { "Window opacity", "shellOpacity", "slider", nil, 0.35, 1, 0.05 },
    { "Content opacity", "panelOpacity", "slider", nil, 0.35, 1, 0.05 },
    { "Controls opacity", "controlOpacity", "slider", nil, 0.35, 1, 0.05 },
    { "Border opacity", "borderOpacity", "slider", nil, 0, 1, 0.05 },
    { "Surface depth", "materialDepth", "slider", nil, 0, 1, 0.05 },
    { "Shaded surfaces", "gradient", "toggle" },
    { "Light direction", "gradientDirection", "dropdown", { "VERTICAL", "HORIZONTAL" } },
    { "Shading strength", "gradientStrength", "slider", nil, 0, 1, 0.05 },
}

local ART_ROWS = {
    { "window", "Window artwork", "dropdown", "artWindow" },
    { "texture", "Window image", "dropdown", "artTexture" },
    { "opacity", "Image opacity", "slider", "artOpacity", 0, 1, 0.05 },
    { "shade", "Darken image", "slider", "artShade", 0, 1, 0.05 },
    { "keep", "Keep aspect ratio", "toggle", "artKeep" },
    { "aspect", "Image width / height", "slider", "artAspect", 0.25, 4, 0.01 },
    { "zoom", "Image zoom", "slider", "artZoom", 1, 3, 0.05 },
    { "x", "Image focus X", "slider", "artX", 0, 1, 0.05 },
    { "y", "Image focus Y", "slider", "artY", 0, 1, 0.05 },
    { "fade", "Fade in on open", "toggle", "artFade" },
}

local function ArtworkRow(skin, spec)
    local key, label, kind = spec[1], spec[2], spec[3]
    local path = "theme." .. spec[4]
    local function Active()
        local theme = skin.DB.theme
        return theme.windowArt[theme.artWindow] or skin.ArtworkDefaults
    end
    local function Get()
        if key == "window" then return skin.DB.theme.artWindow end
        return Active()[key]
    end
    local function Set(value)
        if Suite.IsSecret(value) then return false end
        local name = key == "window" and value or skin.DB.theme.artWindow
        if type(name) ~= "string" then return false end
        return Change(skin, label, path .. "." .. name, function() return skin.Theme.SetWindowArtwork(name, key, value) end)
    end
    local row = Row(kind, label, path, "material", Get, Set, nil, spec[5], spec[6], spec[7])
    if key == "window" then
        row.values = function()
            local choices = {}
            for _, item in ipairs(skin.ArtworkWindows) do
                -- A window this client lacks is listed only while it is the current choice.
                if item.forever ~= false or not Suite.Client.isForever or item[1] == Get() then
                    choices[#choices + 1] = { value = item[1], text = Tr(item[2]) }
                end
            end
            return choices
        end
        row.tooltip = Tr("Choose a window first. Image settings below affect only that window.")
    elseif key == "texture" then
        row.values = function() return Kit.SolidTextureValues(skin, Get()) end
        row.tooltip = Tr("None restores the shared background.")
    else
        row.unavailable = function()
            if Active().texture == "" then return Tr("Choose a window image first.") end
            if key == "aspect" and not Active().keep then return Tr("Enable Keep aspect ratio first.") end
            if key == "fade" and skin.DB.theme.reduceMotion then return Tr("Disabled while Reduced motion is on.") end
        end
        if key == "aspect" then row.tooltip = Tr("Divide image width by height. Use 0.5 for a portrait twice as tall as it is wide.") end
        if key == "x" or key == "y" then row.tooltip = Tr("Moves the cropped area. Zoom in to make room for movement.") end
    end
    return row
end

function Kit.BuildMaterial(ctx, b, skin)
    local material = {}
    for _, spec in ipairs(MATERIAL_SPECS) do
        ConfigRow(skin, material, "material", spec[1], "theme", spec[2], spec[3], spec[4], spec[5], spec[6], spec[7],
            skin.Theme.SetAppearance)
        local row = material[#material]
        if spec[2] == "solidSurfaces" then
            row.tooltip = Tr("Removes window and panel translucency for a solid, opaque look.")
        elseif spec[2] == "solidTexture" then
            row.values = function() return Kit.SolidTextureValues(skin) end
            row.unavailable = function()
                if not skin.DB.theme.solidSurfaces then return Tr("Solid backgrounds") .. "  ·  " .. Tr("Off") end
            end
        elseif spec[2] == "shellOpacity" or spec[2] == "panelOpacity" or spec[2] == "controlOpacity" then
            row.unavailable = function()
                if skin.Theme.IsAllSolidSurfaces() then return Tr("Disabled while Solid backgrounds is on.") end
            end
        elseif spec[2] == "gradientDirection" or spec[2] == "gradientStrength" then
            row.unavailable = function()
                if not skin.DB.theme.gradient then return Tr("Requires shaded surfaces.") end
            end
        end
    end
    for _, spec in ipairs(ART_ROWS) do material[#material + 1] = ArtworkRow(skin, spec) end
    Section(ctx, b, "material", "Glass and surfaces",
        "Adjust the glass effect while keeping your colors and window coverage.", material, true)
end

function Kit.AddAlertRows(rows, skin)
    ConfigRow(skin, rows, "windows", "Loss of control alerts", "hud", "lossOfControl", "toggle",
        nil, nil, nil, nil, function(_, value) return skin.SemanticHUD.SetLossOfControlEnabled(value) end)
    local labels = { theme = "Theme", accentBright = "Bright accent", accentAlt = "Secondary accent" }
    for _, spec in ipairs({
        { "Look", "look" }, { "Background opacity (%)", "opacity" },
        { "Icon size", "iconSize" }, { "Font size", "fontSize" }, { "Countdown size", "countdownSize" },
        { "Border thickness", "border" }, { "Corners", "shape" },
        { "Show icon border", "iconBorder", "toggle" }, { "Glow", "glow", "toggle" },
        { "Label color", "label" }, { "Countdown color", "countdown" },
    }) do
        local label, key = spec[1], spec[2]
        local choices, bounds = skin.AlertChoices[key], skin.AlertRanges[key]
        local id = "controlAlert." .. key
        rows[#rows + 1] = Row(bounds and "slider" or spec[3] or "dropdown", label, id, "windows",
            function() return skin.DB.controlAlert[key] end,
            function(value)
                Change(skin, label, id, function() return skin.SemanticHUD.SetAlertOption(key, value) end)
            end, choices and Values(choices, labels), bounds and bounds[1], bounds and bounds[2], 1)
    end
end

-- One rounded shape for every skinned window and menu; the radius applies
-- while the toggle is on.
function Kit.AddWindowRoundingRows(shape, skin)
    ConfigRow(skin, shape, "shape", "Round all windows and menus", "geometry", "roundWindows", "toggle",
        nil, nil, nil, nil, skin.Theme.SetWindowRounding)
    shape[#shape].tooltip = Tr("Gives every skinned window, menu and popup the same rounded corners.")
    ConfigRow(skin, shape, "shape", "Window corner radius", "geometry", "windowRadius", "dropdown",
        skin.WindowRadii, nil, nil, nil, skin.Theme.SetWindowRounding)
    shape[#shape].unavailable = function()
        if skin.DB.geometry.roundWindows ~= true then return Tr("Turn on Round all windows and menus.") end
    end
end

Kit.Engine, Kit.LoadedEngine, Kit.Change, Kit.Meta, Kit.Values = Engine, LoadedEngine, Change, Meta, Values
Kit.Row, Kit.Section, Kit.ResetSkinSection, Kit.SkinDefault = Row, Section, ResetSkinSection, SkinDefault
Kit.SkinColorRow, Kit.ConfigRow = SkinColorRow, ConfigRow

local CHARACTER_TOGGLES = {
    { "Character details", "characterDetails", "enabled", "CharacterDetails" },
    { "Expanded details", "characterDetails", "expanded", "CharacterDetails" },
    { "Character quality of life style", "characterDetails", "styleEQoL", "CharacterDetails" },
    { "Inline gear", "characterDetails", "inlineGear", "CharacterDetails" },
    { "Item level", "characterDetails", "showItemLevel", "CharacterDetails" },
    { "Enchants", "characterDetails", "showEnchants", "CharacterDetails" },
    { "Gems and sockets", "characterDetails", "showGems", "CharacterDetails" },
    { "Upgrade track", "characterDetails", "showUpgradeTrack", "CharacterDetails" },
    { "Durability", "characterDetails", "showDurability", "CharacterDetails" },
    { "Wide layout", "characterDetails", "wideLayout", "CharacterDetails" },
    { "Character stats", "characterStats", "enabled", "CharacterStats" },
    { "Diminishing returns", "characterStats", "diminishingReturns", "CharacterStats" },
}

local CHARACTER_HELP = "A new character view needs a reload; you are asked first."
local function RetailCharacterOption()
    return "This feature is available only in Retail"
end

-- The character window skin rows (Character view and the detail toggles), by setting id ("character.view",
-- "characterDetails.expanded", ...): the HUD page's Character Panel tab shows them as rows of its parts.
local function CharacterRows()
    local character = {
        Row("dropdown", "Character view", "character.view", "character",
            function()
                local engine = LoadedEngine()
                return engine and engine.DB.characterDetails.view or "modern"
            end,
            function(value)
                local skin = Engine()
                local function Apply()
                    Change(skin, "Character view", "character.view", function() return skin.CharacterDetails.SetView(value) end)
                end
                -- N11: a view that needs a reload asks first; "Not now" writes nothing (the dropdown reads the old view).
                local details = skin and skin.CharacterDetails
                if details and details.ViewNeedsReload and details.ViewNeedsReload() and skin.DB.characterDetails.view ~= value then
                    return P.Confirm("character-view-reload",
                        Tr("The Character window shows the new view only after a reload. Reload now?"), Apply, Tr("Reload"), Tr("Not now"))
                end
                Apply()
            end,
            Values({ "modern", "list", "classic" })),
    }
    local retail = Suite.Client.modernEquipment == true
    local function Available()
        if not retail and not Suite.Client.isForever then return RetailCharacterOption() end
        if not LoadedEngine() then return "The Suite skin engine is unavailable." end
    end
    local help = Suite.Client.isForever
        and "Extra details also appear in the inspect window."
        or CHARACTER_HELP
    character[1].unavailable = Available
    -- CharacterBasicPreview paints a trial without touching the skin database
    -- or entering the change handler's reload confirmation.
    character[1].previewModule = "characterPanel"
    character[1].previewKey = function() return "character.view" end
    character[1].previewValues = function(value) return { previewCharacterView = value } end
    for _, spec in ipairs(CHARACTER_TOGGLES) do
        local label, group, key, api = spec[1], spec[2], spec[3], spec[4]
        local row = Row("toggle", label, group .. "." .. key, "character",
            function()
                local engine = LoadedEngine()
                return engine and engine.DB[group][key]
            end,
            function(value)
                local skin = Engine()
                Change(skin, label, group .. "." .. key, function() return skin[api].SetOption(key, value) end)
            end)
        row.unavailable = not retail and (key == "wideLayout" or key == "showUpgradeTrack" or api == "CharacterStats")
            and RetailCharacterOption or Available
        character[#character + 1] = row
    end
    return character, help
end

function Kit.CharacterRow(id)
    for _, row in ipairs((CharacterRows())) do
        if row.id == id then return row end
    end
end

function Kit.BuildCharacter(ctx, b)
    if not Suite.Client.AddOnEnabled("MSUF_Suite_Skin") then return end
    local route = { page = "suite_hud", section = "suite_hud_characterPanel_equipment" }
    local character, help = CharacterRows()
    for _, row in ipairs(character) do
        local identity = P.Meta(route.page, "skin", row.id, "setting", route.section)
        for key, value in pairs(identity) do row[key] = value end
        row.pageKey = route.page
    end
    Section(ctx, b, "character", "Character and equipment", help, character, false, nil, nil, route)
end

function Kit.ResetCharacter()
    local skin = LoadedEngine()
    if not skin then return end
    local defaults = Suite.SuiteProfiles.PageSkinDefaults(skin) or skin.Database.CreateFactoryProfile()
    skin.DB.characterDetails, skin.DB.characterStats = defaults.characterDetails, defaults.characterStats
    skin.Adapters.ApplyAll()
    skin.Registry.NotifyListeners("characterDetails", "reset")
end
