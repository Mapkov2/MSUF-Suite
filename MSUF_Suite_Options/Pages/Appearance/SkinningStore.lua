local _, P = ...
-- The Skinning editor's settings store (pattern v2). Skin settings are no
-- catalog rules: their rows are the page's own row declarations (Appearance.lua
-- Build* functions, AppearanceKit, AppearanceAddons, AppearanceQuests), which
-- Kit.CollectRows hands over without building widgets. They are indexed once
-- per loaded engine by registry key ("skin:<path>", from the row's search
-- identity msufsuite.skin.<path>). "bnetToast:<rule>" keys are rules of the
-- Quality of Life catalog module bnetToast that this page hosts.
-- Everything here runs on demand (page build, a search hit, a repaint): never
-- per frame, never in combat for the engine load (Kit.Engine refuses it).
local Suite = P.Suite
local Tr = P.Tr
local Kit = P.SkinPageKit
local Store = {}
P.SkinningStore = Store
local TOAST = "bnetToast"
local index

-- The loaded skin engine, without loading it.
function Store.Loaded() return Kit.LoadedEngine() end

local function Collect(skin)
    local rows = {}
    local function Add(list)
        for _, row in ipairs(list or {}) do
            local path = type(row.settingKey) == "string" and row.settingKey:match("^msufsuite%.skin%.(.+)$")
            if path and not rows["skin:" .. path] then rows["skin:" .. path] = row end
        end
    end
    Kit.CollectRows({ collect = function(_, list, context) Add(list) Add(context) end }, skin)
    return rows
end

-- The rows of the loaded engine, built once per engine (a profile switch keeps
-- them: every getter reads skin.DB when it runs).
local function Index()
    local skin = Store.Loaded()
    if not skin then return nil end
    if not index or index.skin ~= skin then index = { skin = skin, rows = Collect(skin) } end
    return index
end

-- The page row of a skin key (kind, label, get, set, values, ...), or nil.
function Store.Row(key)
    local found = type(key) == "string" and key:sub(1, 5) == "skin:" and Index()
    return found and found.rows[key] or nil
end

------------------------------------------------------------------ toast rules
function Store.ToastRule(key)
    local name = type(key) == "string" and key:match("^" .. TOAST .. ":(.+)$")
    local catalog = name and P.catalog[TOAST]
    return catalog and catalog.rules[name] or nil, name
end

-- The toast's part is here while this page hosts it (QualityOfLifeOwners).
function Store.ToastHere()
    return P.catalog[TOAST] ~= nil and P.QoLOwners.PageFor(TOAST) == "suite_skin" and P.Available(TOAST) == true
end

------------------------------------------------------------------ values
function Store.Value(key)
    local rule, name = Store.ToastRule(key)
    if rule then return P.Get(TOAST, name) end
    local row = Store.Row(key)
    if row and row.get then return row.get() end
end

local function OffValue(record)
    if record and record.off ~= nil then return record.off end
    return false
end

-- Whether a switch setting is on (a choice switch: not its off value).
function Store.On(key, record)
    if key == "skin:enabled" then return P.SkinningEnabled() end
    -- The initial Style list only needs these two switches. Defer the full row catalog until a detail opens.
    if key == "skin:skins.microMenu" then
        local skin = Store.Loaded()
        return skin and skin.DB.skins.microMenu == true or false
    end
    local value = Store.Value(key)
    if value == nil then return false end
    return value ~= OffValue(record)
end

-- Writes a switch setting; true when written (refused in combat).
function Store.SetOn(key, record, on)
    if P.Combat() then return false end
    if key == "skin:enabled" then return P.SetSkinningEnabled(on) ~= false end
    local value = on and (record and record.on ~= nil and record.on or true) or OffValue(record)
    local rule, name = Store.ToastRule(key)
    if rule then return P.Set(TOAST, name, value) ~= false end
    local row = Store.Row(key)
    if not (row and row.set) then return false end
    row.set(value)
    return true
end

------------------------------------------------------------------ changed / reset
local factory

-- The factory value of a skin path, read the way its row's getter reads it:
-- the old section reset's mapping (Kit.SkinDefault), the font as a selection,
-- Micro Bar look values from the factory preset, colors as { r, g, b, a }.
-- The Retail look's panel placement of the Micro Bar (beside the damage
-- meter) is that client's default: while the bar sits there, these keep it;
-- elsewhere they reset to the factory profile's own value (the Retail look's
-- 0.7 and 6), never to the Micro Bar style's.
local PANEL_KEYS = { ["icons.microMenu.scale"] = true, ["icons.microMenu.buttonsPerLine"] = true }

local function FactoryValue(skin, path)
    factory = factory or skin.Database.CreateFactoryProfile()
    if type(factory) ~= "table" then return nil end
    if path:match("^addonSkins%.looks%.[^.]+%.") then return false end
    if path == "font.path" then return factory.typography.customPath or "" end
    if path == "font.face" then return skin.Typography.SelectionOf(factory.typography) end
    if path == "theme.preset" then
        local palette = Kit.SkinDefault(factory, path)
        local look = skin.LookPresets[factory.theme.look]
        return look and look.palette == palette and "style" or palette
    end
    if path == "theme.smoothScrolling" then
        local theme = factory.theme
        return theme.smoothScrolling == false and "native" or theme.adaptiveScrolling == true and "adaptive" or "smooth"
    end
    if path == "theme.windowAnimations" then
        return factory.theme.windowAnimations or skin.DB.theme.menuAnimations == false and "off" or "subtle"
    end
    local live = skin.DB.icons.microMenu
    if PANEL_KEYS[path] then
        local name = path:match("^icons%.microMenu%.(.+)$")
        if skin.IsRetailPanelMicroBar(live) then return live[name] end
        local own = factory.icons and factory.icons.microMenu and factory.icons.microMenu[name]
        if own ~= nil then return own end
    end
    -- Color rows, including Micro Menu, use the factory palette. Only
    -- icons.microMenu settings below take their defaults from the bar preset.
    local micro = path:match("^icons%.microMenu%.(.+)$")
    -- Beside the damage meter that look also aligns the bar's gaps to the panel.
    if micro == "spacing" or micro == "padding" then
        local aligned = setmetatable({}, { __index = live })
        if skin.AlignRetailPanelMicroBar(aligned) then return aligned[micro] end
    end
    local preset = micro and skin.MicroMenuPresetValues[factory.icons.microMenu.preset]
    if preset and preset[micro] ~= nil then return preset[micro] end
    return Kit.SkinDefault(factory, path)
end

local function Same(a, b)
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.0001 end
    return a == b
end

local function SameColor(row, default)
    local r, g, blue, alpha = row.get()
    return Same(r, default[1]) and Same(g, default[2]) and Same(blue, default[3]) and Same(alpha or 1, default[4] or 1)
end

local function Default(skin, key)
    local row = Store.Row(key)
    if not (row and row.get and row.set) then return nil end
    local default = FactoryValue(skin, key:sub(6))
    if row.kind == "color" and type(default) ~= "table" then return nil end
    return default, row
end

local function ColorSnapshot(r, g, b, a)
    if P.Suite.IsSecret(r) or P.Suite.IsSecret(g) or P.Suite.IsSecret(b) or P.Suite.IsSecret(a) then return nil end
    return table.concat({ r, g, b, a or 1 }, ",")
end

-- The value a reset writes to the key: a skin color as { r, g, b, a }.
function Store.DefaultValue(key)
    local rule, name = Store.ToastRule(key)
    if rule then return P.LookValue(TOAST, name) end
    local skin = Store.Loaded()
    if skin then return (Default(skin, key)) end
end

function Store.ResetValues(key)
    local rule = Store.ToastRule(key)
    if rule then return Store.Value(key), rule.default, rule end
    local skin = Store.Loaded()
    if not skin then return end
    local default, row = Default(skin, key)
    if row and row.kind == "color" then return ColorSnapshot(row.get()) end
    return Store.Value(key), default
end

-- Changed: a skin toggle, choice, value or color that differs from the factory profile.
function Store.Changed(key)
    local skin = Store.Loaded()
    if skin and Kit.WindowArtField(key:sub(6)) then
        local default, row = Default(skin, key)
        return row and default ~= nil and not Same(row.get(), default) or false
    end
    if not skin or not skin.DB.menuEdits or skin.DB.menuEdits[key:sub(6)] ~= true then return false end
    local default, row = Default(skin, key)
    if default == nil then return false end
    if key == "skin:font.face" then
        local current, original = skin.DB.typography, factory.typography
        if current.face ~= original.face or current.sharedMediaFont ~= original.sharedMediaFont then return true end
    end
    if key == "skin:theme.solidSurfaces" then
        local scopes = skin.DB.theme.solidSurfaceScopes
        if type(scopes) == "table" then
            for _, scope in ipairs(skin.SolidSurfaceScopes or {}) do
                if scopes[scope] == false then return true end
            end
        end
    end
    if row.kind == "color" then return not SameColor(row, default) end
    return not Same(row.get(), default)
end

-- The dropdown already lists the primary styles first, then all legacy styles.
local function Styles()
    return Store.Row("skin:theme.look").values
end

-- Choosing a palette detaches the style. Recover its colors from the retained appearance and geometry.
function Store.StylePalette(skin)
    local theme = skin.DB.theme
    local current = skin.LookPresets[theme.look]
    if current and current.palette then return current.palette end
    for _, entry in ipairs(Styles()) do
        local look, match = skin.LookPresets[entry.value], true
        for key, value in pairs(look.appearance or {}) do
            if not Same(theme[key], value) then match = false break end
        end
        if match then
            for key, value in pairs(look.geometry or {}) do
                if not Same(skin.DB.geometry[key], value) then match = false break end
            end
        end
        if match and look.palette then return look.palette end
    end
    return skin.LookPresets[skin.Defaults.theme.look].palette
end

-- Whether every color a style owns is the profile's own again. No style owns the window outline's (Theme.SetColor),
-- and a role in the class color keeps the style's under it (Theme.SetClassColor).
local function WearsColors(theme, colors)
    local classed, under = theme.classColors or {}, theme.classColorBase or {}
    for key, color in pairs(colors) do
        if key ~= "windowOutline" then
            local own = classed[key] == true and under[key] or theme.colors[key]
            if not own then return false end
            for channel = 1, 4 do
                if not Same(own[channel] or 1, color[channel] or 1) then return false end
            end
        end
    end
    return true
end

-- The same for its other values (appearance, geometry).
local function WearsShape(skin, probe)
    for key, value in pairs(probe.theme) do
        if key ~= "look" and key ~= "preset" and key ~= "colors" and not Same(skin.DB.theme[key], value) then return false end
    end
    for key, value in pairs(probe.geometry) do
        if not Same(skin.DB.geometry[key], value) then return false end
    end
    return true
end

-- A reset writes through rows whose setters detach the style, a color's the palette too ("Custom"); once every
-- color is a style's own again, Color palette shows its palette, and with every other value Style shows the style.
local function KeepStyle(skin)
    local theme = skin.DB.theme
    if theme.look ~= "custom" or not skin.Theme.StyleProfile then return end
    for _, entry in ipairs(Styles()) do
        local name, probe = entry.value, { theme = {}, geometry = {} }
        local palette = skin.LookPresets[name].palette
        if (theme.preset == "custom" or theme.preset == palette) and skin.Theme.StyleProfile(probe, name)
            and WearsColors(theme, probe.theme.colors) then
            theme.preset = palette
            if WearsShape(skin, probe) then
                theme.look = name
                return
            end
        end
    end
end

-- The look and palette reset last: they set the colors and materials the other keys reset to, and a color
-- write marks the look custom. The Micro Bar's gaps depend on the placement its other keys reset to.
-- Each image row reads the selected window at write time. Reset the selector only after its image fields.
local LAST = { ["skin:theme.look"] = true, ["skin:theme.preset"] = true, ["skin:theme.artWindow"] = true,
    ["skin:icons.microMenu.spacing"] = true, ["skin:icons.microMenu.padding"] = true }

-- Resets skin keys to the factory profile through their own rows, as one
-- history step with one repaint; more() runs inside it (the toast rules).
function Store.Reset(keys, more)
    local skin = Store.Loaded()
    if P.Combat() or not skin then return false end
    local ordered, last = {}, {}
    for _, key in ipairs(keys) do
        local list = LAST[key] and last or ordered
        list[#list + 1] = key
    end
    table.sort(last, function(a, b) return a > b end)
    for _, key in ipairs(last) do ordered[#ordered + 1] = key end
    local done = false
    local result = P.WithHistory(Tr("Reset"), "suite:skin.reset", function()
        Kit.batch = true
        for _, key in ipairs(ordered) do
            local default, row = Default(skin, key)
            if default ~= nil and row.kind == "color" then
                row.set(default[1], default[2], default[3], default[4] or 1)
            elseif default ~= nil and key == "skin:theme.look" then
                P.SkinningLooks.Reset(skin, default)
            elseif default ~= nil then
                -- Following MSUF keeps the previous face for ordinary switches. A reset
                -- also restores the saved selection underneath it before the owner repaints.
                if key == "skin:font.face" then
                    skin.DB.typography.face = factory.typography.face
                    skin.DB.typography.sharedMediaFont = factory.typography.sharedMediaFont
                elseif key == "skin:theme.solidSurfaces" and skin.Theme.SetSolidSurfaceScope then
                    skin.Theme.SetSolidSurfaceScope("all", true)
                end
                row.set(Suite.CopyValue(default))
                -- A new profile stores no mode: its windows follow the menu animations.
                if key == "skin:theme.windowAnimations" then skin.DB.theme.windowAnimations = factory.theme.windowAnimations end
            end
            if default ~= nil and skin.DB.menuEdits then
                local restored = row.kind == "color" and SameColor(row, default) or Same(row.get(), default)
                if restored then skin.DB.menuEdits[key:sub(6)] = nil end
            end
            done = done or default ~= nil
        end
        KeepStyle(skin)
        Kit.batch = nil
        if more then done = more() or done end
        return done
    end)
    Kit.batch = nil
    P.Refresh()
    return result ~= false and done
end

-- Writes several keys (skin keys through their rows, toast rules) as one
-- history step with one repaint: the preview's grips, drags and nudges.
function Store.Write(label, values)
    if P.Combat() or not Store.Loaded() then return false end
    local toast = {}
    local result = P.WithHistory(Tr(label), "suite:skin.preview", function()
        Kit.batch = true
        for key, value in pairs(values) do
            local _, name = Store.ToastRule(key)
            local row = not name and Store.Row(key)
            if name then toast[name] = value elseif row then row.set(value) end
        end
        Kit.batch = nil
        if next(toast) then return P.SetMany(TOAST, toast) ~= false end
        return true
    end)
    Kit.batch = nil
    P.Refresh()
    return result ~= false
end

-- A copy of a row for one place on the page: its own section id (the
-- control's search identity stays the row's), translated label kept.
function Store.Placed(row, sectionId)
    local copy = {}
    for field, value in pairs(row) do copy[field] = value end
    copy.sectionId = sectionId or row.sectionId
    if row.kind == "color" and not copy.getColorTargets then
        copy.getColorTargets = function()
            local skin = Store.Loaded()
            return skin and { P.SkinColorTarget(skin, row) } or {}
        end
    end
    return copy
end

-- The label of a key for search and rows (registry labels, toast rule labels).
function Store.Label(key, labels)
    local rule = Store.ToastRule(key)
    if rule then return rule.label end
    return labels and labels[key] or nil
end

