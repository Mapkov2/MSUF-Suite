local _, P = ...
-- Skinning's four tabs share the preview and navigation. The registry maps
-- the three editing scopes and search targets even before the skin loads.
local Tr = P.Tr
local Store, Editors = P.SkinningStore, P.SkinningEditors
local ID, TOAST = "skinning", "bnetToast"
local Editor = {}
P.SkinningEditor = Editor

------------------------------------------------------------------ availability
local AVAILABLE = {
    -- The store has the grip style row only while MSUF's grip renderer is there
    -- (Kit.GripRows); before the engine loads (cold search) the part counts.
    gripRenderer = function()
        local skin = Store.Loaded()
        return not skin or skin.WindowControlChrome and skin.WindowControlChrome.SetGripStyle ~= nil
    end,
    blizzardMeter = function() return not P.S.OwnsBlizzardSurface("damageMeter") end,
    toastOnSkinPage = function() return Store.ToastHere() end,
}
-- The answers above change while the menu is open (the Suite meter's switch, the engine's load): the search index
-- that left their settings out, or kept them, belongs to one set of answers.
local function AvailabilityStamp()
    local stamp = ""
    for code, check in pairs(AVAILABLE) do
        if not check() then stamp = stamp .. "\031" .. code end
    end
    return stamp
end
local REASONS = {
    gripRenderer = "Needs MSUF's resize grip.",
    blizzardMeter = "The Suite damage meter replaces Blizzard's meter.",
    toastOnSkinPage = "Set on the Quality of Life page.",
    addonNotInstalled = "Not installed.",
}

local addonDefs, addonInstalled = nil, {}
local function AddonInstalled(id)
    if not id then return true end
    local cached = addonInstalled[id]
    if cached ~= nil then return cached end
    if C_AddOns.GetNumAddOns() == 0 then return true end
    if not addonDefs then
        addonDefs = {}
        for _, entry in ipairs(P.Suite.AddonSkinDefinitions) do addonDefs[entry.id] = entry end
    end
    local entry = addonDefs[id]
    if not entry or not entry.addons then
        addonInstalled[id] = true
        return true
    end
    local found = false
    for _, name in ipairs(entry.addons) do
        if C_AddOns.DoesAddOnExist(name) then
            found = true
            break
        end
    end
    addonInstalled[id] = found
    return found
end

local function OnClient(value)
    if not value then return true end
    return (value == "forever") == (P.Suite.Client.isForever == true)
end

-- Why a part is not here now (a code of its row's `available`), or nil.
local function Missing(part)
    local code = part and part.row and part.row.available
    local check = code and AVAILABLE[code]
    if check and not check() then return code end
end

local function KeyAvailable(mod, key)
    local part = mod.registry.PartOf(key)
    local record = mod.registry.Setting(key)
    if not part or not record or not OnClient(part.row.client) or not OnClient(record.client) then return false end
    -- Micro Bar layout fields kept for the standalone skin window have no integrated controls.
    if part.key == "microBar" and record.noControl and record.keep then return false end
    if key:find("^" .. TOAST .. ":") then return Store.ToastHere() and Store.ToastRule(key) ~= nil end
    return Missing(part) == nil
end

------------------------------------------------------------------ labels
local labels
local function Labels(mod)
    if labels then return labels end
    labels = {}
    for key, label in pairs(mod.spec.labels and mod.spec.labels() or {}) do labels[key] = label end
    local catalog = P.catalog[TOAST]
    for name, rule in pairs(catalog and catalog.rules or {}) do
        if rule.label then labels[TOAST .. ":" .. name] = rule.label end
    end
    return labels
end

------------------------------------------------------------------ switches
local function PresenceList(mod, part, scope)
    mod.skinPresence = mod.skinPresence or {}
    local id = part.key .. ":" .. tostring(scope)
    local list = mod.skinPresence[id]
    if not list then
        list = mod.registry.PresenceFor(part, scope)
        mod.skinPresence[id] = list
    end
    return list
end

-- The part's switch (rows.Presence): its presence setting from the store.
local function Presence(mod, part, scope)
    part = type(part) == "table" and part or mod.registry.Part(part)
    local list = part and PresenceList(mod, part, scope) or {}
    local key = list[1]
    if not key then return list, nil, false end
    -- The module's own answer for the whole part (REGISTRY_FORMAT's Presence) wins.
    local hook = mod.adapter.Presence
    local own = hook and hook(part, scope)
    if own ~= nil then return list, own == true, false end
    return list, Store.On(key, mod.registry.Setting(key)), false
end

------------------------------------------------------------------ changed / reset
-- A toast setting differs from its Look's value (the Look key itself never counts).
local function ToastChanged(key)
    local rule, name = Store.ToastRule(key)
    if not rule then return nil end
    if not P.Edited(TOAST, name) then return false end
    local look = P.catalog[TOAST].look
    if name == (look and look.key or "look") then return false end
    local preset = look and look.presets and look.presets[P.Get(TOAST, look.key)]
    local default = preset and preset[name]
    if default == nil then default = rule.default end
    local value = P.Get(TOAST, name)
    if type(value) == "number" and type(default) == "number" then return math.abs(value - default) > 0.0001 end
    return value ~= default
end

-- Whether a key differs from its factory or Look value (the preview's exact fields mark it).
function Editor.KeyChanged(key)
    local toast = ToastChanged(key)
    if toast ~= nil then return toast end
    return Store.Changed(key)
end

-- The inspector marks no key the preview edits (its exact field does).
local function Changed(mod, key)
    local record = mod.registry.Setting(key)
    if not record or mod.registry.PreviewEdited(record) then return false end
    return Editor.KeyChanged(key)
end

-- One undo step for the whole reset: skin keys and toast rules together.
local function Reset(keys)
    if P.Combat() or #keys == 0 then return false end
    local toast, skin = {}, {}
    for _, key in ipairs(keys) do
        local _, name = Store.ToastRule(key)
        if name then toast[#toast + 1] = name else skin[#skin + 1] = key end
    end
    return Store.Reset(skin, #toast > 0 and function() return P.ResetRules(TOAST, nil, nil, toast) ~= false end or nil)
end

-- A value's text as its control shows it: toast rules like any catalog rule, colors as hex digits, choices by name.
local function Format(key, value)
    if value == nil then value = Store.Value(key) end
    local rule, row = Store.ToastRule(key), Store.Row(key)
    if rule then return P.EditorSettingRows.FormatValue(rule, value) end
    if type(value) == "table" then
        return ("#%02x%02x%02x"):format(math.floor(value[1] * 255 + 0.5), math.floor(value[2] * 255 + 0.5), math.floor(value[3] * 255 + 0.5))
    end
    -- A list, or a function that reads the list when the dropdown opens.
    local choices = row and row.values
    if choices and type(choices) ~= "table" then choices = choices() end
    for _, choice in ipairs(choices or {}) do
        if choice.value == value then return choice.text end
    end
    if type(value) == "boolean" then return Tr(value and "On" or "Off") end
    if type(value) == "number" then return tostring(math.floor(value * 100 + 0.5) / 100) end
    if value == "" then return Tr("None") end
    return value ~= nil and Tr(tostring(value)) or ""
end

------------------------------------------------------------------ colors
-- Each home color uses the same profile-aware target as the global Colors page.
local function HostColor(key)
    local skin, row = Store.Loaded(), Store.Row(key)
    if not skin or not row or row.kind ~= "color" then return end
    local target = P.SkinColorTarget(skin, row, row.id)
    target.openPicker = P.SkinColorFocus.Open
    return target
end

-- The switch beside a skin color: the player's class color, read once per login (skin Theme.ApplyClassColors). A plain
-- on/off: no menu edit (reset mark), off brings the color back. It sits at the row's right edge on the swatch's line,
-- however long the color's name wraps.
local CLASS_SWITCH_W = 130
local function ClassColorSwitch(env, row, color)
    local skin, role = Store.Loaded(), color.id
    if not (skin and skin.Theme.SetClassColor and skin.Defaults.theme.colors[role]) then return end
    local switch = P.M.BindToggleAt(env.ctx, row.frame, Tr("Class color"), 16 + env.controlWidth - CLASS_SWITCH_W, 0,
        CLASS_SWITCH_W - 36, function() return skin.Theme.IsClassColor(role) end, function(on)
            return P.SkinPageKit.Change(skin, "Class color", "classColor." .. role,
                function() return skin.Theme.SetClassColor(role, on == true) end)
        end)
    P.StyleMenuControl(switch)
    if row.frame.SetMouseMotionEnabled then
        row.frame:SetMouseMotionEnabled(true)
        P.SkinColorFocus.Bind(row.frame, skin, role, color.label)
    end
    P.SkinColorFocus.Bind(row.widgets[1], skin, role, color.label)
    P.SkinColorFocus.Bind(switch, skin, role, color.label)
    P.M.AddTooltip(switch, Tr("Class color"), Tr("Uses your character's class color, checked once when you log in."),
        { hook = true })
    row.widgets[#row.widgets + 1] = switch
end

------------------------------------------------------------------ preview
-- The part's element in the preview: its first handle there.
local function HandleOf(part, preview)
    local meta = P.SkinningPreviewMeta.handles
    for _, handle in ipairs(part.handles or {}) do
        if meta[handle] and (not preview or preview.handles[handle]) then return handle end
    end
end

-- The element that edits a geometry key (its moves or resizes).
local function HandleFor(part, key, preview)
    for _, id in ipairs(part.handles or {}) do
        local spec = P.SkinningPreviewMeta.handles[id]
        local moves = spec and spec.moves and (spec.moves.x == key or spec.moves.y == key)
        for _, resize in ipairs(spec and spec.resizes or {}) do if resize.key == key then moves = true end end
        if moves and (not preview or preview.handles[id]) then return id end
    end
    return HandleOf(part, preview)
end

local function RefreshGrips(ui)
    P.SkinningPreviewGrips.Refresh(ui)
end

local function SelectInPreview(mod, partKey, key, ui)
    local preview = ui and ui.skinPreview
    local part = mod.registry.Part(partKey)
    local handle = part and preview and HandleFor(part, key, preview)
    if not handle then return false end
    preview.Select(handle)
    RefreshGrips(ui)
    if key and ui.fieldBar then ui.fieldBar:FocusField(key) end
    return true
end

-- The whole row keeps one name on every tab: its switch turns all of Skinning on or off (skin:enabled), so a
-- tab name ("All windows") would promise less than it does. Its description and the sample window's title follow the tab.
local GLOBAL_SUB = { style = "Style, palette, motion", windows = "Window controls and layout", addons = "Integrations and addon windows" }
local SUBJECTS = { windows = "Blizzard window", addons = "Addon window" }

-- What the preview draws for a part: its stage (the Micro Bar, the toast, the damage meter; else the sample
-- window) and, in the window, the title of the window the part is about.
local function ShowStage(mod, ui, part)
    local preview = ui and ui.skinPreview
    if not preview then return end
    local row = part.row
    preview.addonId, preview.stagePart = row.addon, part.key
    preview.SetStage(row.stage or "window", row.subject or SUBJECTS[P.EditorRegistry.Scope(mod)])
end

-- Keep the preview and whole row description in sync when building or switching tabs.
local function Sync(mod, ui)
    local scope = P.EditorRegistry.Scope(mod)
    local preview = ui and ui.skinPreview
    if not preview then return end
    local panel = ui.elementPanel
    local def = panel and panel.model.LIST[1]
    if def and def.home and def.home.key == "skin" then
        def.sub = GLOBAL_SUB[scope]
        local row = panel.rowByKey[def.key]
        -- Current hosts read the detail on hover. Older hosts lay out a visible subtitle.
        if row and row.detail then
            row.detail = Tr(def.sub)
        elseif row and row.sub then
            row.subText, row._placeW = Tr(def.sub), nil
            P.ElementList.Layout(panel)
        end
    end
    preview.SetScope(scope)
    preview.Select(nil)
    ShowStage(mod, ui, mod.registry.Part(mod.spec.global))
    RefreshGrips(ui)
end

-- A part chosen anywhere (list, search, preview): the inspector shows it and
-- the preview outlines its element (the one clicked, when the click chose it).
local function Select(mod, ui, part)
    P.SkinningLooks.Show(ui, P.EditorRegistry.Scope(mod))
    ui.inspectedKey = part.key ~= mod.spec.global and part.key or nil
    local preview, picked, frame = ui.skinPreview, ui.previewPick, ui.previewPickFrame
    ui.previewPick, ui.previewPickFrame = nil, nil
    local spec = picked and P.SkinningPreviewMeta.handles[picked]
    if preview then
        ShowStage(mod, ui, part)
        if spec and spec.part == part.key then preview.Select(picked, frame) else preview.Select(HandleOf(part, preview)) end
    end
    RefreshGrips(ui)
    ui:RefreshSelection()
    return true
end

-- A part row under the pointer outlines its element in the preview (thin).
local function Hover(mod, ui, partKey, entering)
    local preview = ui and ui.skinPreview
    local part = preview and mod.registry.Part(partKey)
    local handle = part and HandleOf(part, preview)
    local frame = handle and preview.handles[handle]
    if handle == "addonLook" and part.key ~= preview.stagePart then return end
    if not frame or frame == preview.selectedFrame or not frame:IsVisible() then return end
    P.PreviewInteraction.Outline(frame, entering == true, 1)
end

------------------------------------------------------------------ adapter
-- Exact action links need the view that actually builds the button. A cold search, or an old
-- favourite, asks for this virtual section before the host looks up the control.
local ADDON_OVERLAY = "skin:addonSkins.discovered"
local function InstallActionRoutes(mod)
    local routes
    local function Index()
        if routes then return routes end
        routes = {}
        for _, action in ipairs(mod.spec.actions()) do
            local part, key = action[1], action[2]
            local id = P.Meta(mod.page, "skin", key, "action").controlId
            if id and key ~= "colors" then
                local links = Editors.ActionRows[part]
                local setting = links and links[action[4]]
                if key == "addonSkins.status" or key == "addonSkins.scan" then setting = ADDON_OVERLAY
                elseif part == "microBar" then setting = "skin:icons.microMenu.preset" end
                routes[id] = { part = part, scope = action[4], setting = setting, control = id }
            end
        end
        local launcher = P.Meta(mod.page, ID, "overlay.addonWindows.skin", "action").controlId
        local former = P.Meta(mod.page, ID, "overlay.addonWindows.supportedAddons", "action").controlId
        if launcher then
            routes[launcher] = { part = "skin", scope = "addons", group = "skin", control = launcher }
            if former then routes[former] = routes[launcher] end
        end
        return routes
    end
    local prefix = mod.prefix .. "action_"
    mod.adapter.Redirect = function(target, key)
        -- A saved link to a look its addon no longer has opens the addon's switch.
        local addon = key and key:match("^skin:addonSkins%.looks%.([^.]+)%.")
        local part, group = mod.registry.PartOf("skin:addonSkins." .. (addon or ""))
        if part then
            return mod.page, P.Meta(mod.page, "skin", "addonSkins." .. addon, "setting", mod.registry.SectionId(part, group))
        end
        local route = target.controlId and Index()[target.controlId]
        if not route or not P.Suite.Client.AddOnEnabled("MSUF_Suite_Skin") then return end
        return mod.page, { pageKey = mod.page, controlId = route.control, sectionId = prefix .. route.control, label = target.label }
    end
    local resolve = mod.searchHost.ResolveSection
    mod.searchHost.ResolveSection = function(section)
        if type(section) ~= "string" or section:sub(1, #prefix) ~= prefix then return resolve(section) end
        local route = Index()[section:sub(#prefix + 1)]
        if not route then return resolve(section) end
        local shown
        if route.setting then
            shown = mod.nav.Reveal(route.setting, { kind = route.scope, quiet = true })
        else
            shown = mod.nav.SelectPart(route.part, { kind = route.scope, tab = "all", group = route.group })
        end
        return shown, section
    end
end

local function Adapter(mod)
    return {
        HostLabels = setmetatable({}, { __index = function(_, key) return Labels(mod)[key] end }),
        HostAvailable = function(key) return KeyAvailable(mod, key) end,
        AvailabilityStamp = AvailabilityStamp,
        TargetKey = function(target)
            local id = type(target) == "table" and target.settingKey
            local path = type(id) == "string" and id:match("^msufsuite%.skin%.(.+)$")
            local name = not path and type(id) == "string" and id:match("^msufsuite%." .. TOAST .. "%.(.+)$")
            return path and ("skin:" .. path) or name and (TOAST .. ":" .. name) or nil
        end,
        WritePresence = function(_, _, on, keys)
            local key = keys[1]
            if not key then return false end
            return Store.SetOn(key, mod.registry.Setting(key), on)
        end,
        Blocker = function(_, part)
            if not OnClient(part.row.client) then return "client" end
            local missing = Missing(part)
            if missing then return missing end
            if part.row.addon and not AddonInstalled(part.row.addon) then return "addonNotInstalled" end
        end,
        ReasonText = function(reason) return REASONS[reason] and Tr(REASONS[reason]) or nil end,
        HostColor = HostColor,
        HomesTab = P.SkinningLooks.HomesTab,
        SetHomesTab = function(ui) P.SkinningLooks.Show(ui, P.EditorRegistry.Scope(mod)) end,
        SelectInPreview = function(partKey, key, ui) return SelectInPreview(mod, partKey, key, ui) end,
        Select = function(ui, part) return Select(mod, ui, part) end,
        Hover = function(ui, partKey, entering) return Hover(mod, ui, partKey, entering) end,
        OnScope = function() return Sync(mod, mod.nav.ui) end,
        Editors = {
            toastAnchor = function(env, row, spec) return Editors.ToastAnchor(mod, env, row, spec) end,
            microPresets = function(env, row, spec) return Editors.MicroPresets(mod, env, row, spec) end,
        },
        Overlays = { addonWindows = Editors.AddonWindows },
        Words = { skin = "glass corners theme palette look all windows all addons", window = "corners outline glass",
            material = "glass opaque solid transparent alpha shaded gradient opacity lui elvui",
            grip = "resize grip", microBar = "micro menu", buttons = "hover", menus = "dropdown",
            categories = "coverage generic windows", windows = "blizzard windows checklist", addons = "addon skins checklist" },
    }
end

-- The rows' own hooks for settings without a catalog rule.
local function Install(mod)
    -- The old aggregate Look result now opens the selected addon's settings, or the first supported addon.
    local reveal = mod.nav.Reveal
    mod.nav.Reveal = function(key, options)
        if key == "skin:addonSkins.looks" then
            local ui = mod.nav.ui
            local part = ui and mod.registry.Part(ui.inspectedKey)
            local id = part and part.row.addon or P.Suite.AddonSkinDefinitions[1].id
            key = "skin:addonSkins.looks." .. id .. ".nativeFont"
        end
        return reveal(key, options)
    end
    local rows = mod.rows
    rows.Presence = function(part, scope) return Presence(mod, part, scope) end
    rows.Changed = function(key) return Changed(mod, key) end
    rows.Reset = Reset
    rows.ResetValues = Store.ResetValues
    rows.LookValue = Store.DefaultValue
    rows.Format = Format
    -- The generic color proxy writes RGB. Keep the engine's full RGBA setter, picker and search identity.
    local plain = rows.PlainRows
    rows.PlainRows = function(env, row, data, keys)
        local own = row.spec.editor == "homeColor" and row.spec.record.color and Store.Row(keys[1])
        if own then data[1] = Store.Placed(own, env.sectionId) end
        local bottom = plain(env, row, data, keys)
        if own then ClassColorSwitch(env, row, own) end
        return bottom
    end
    rows.HostRow = function(env, row, spec) return Editors.SkinRow(mod, env, row, spec) end
    rows.CatalogRow = function(env, row, spec) return Editors.ToastRow(mod, env, row, spec) end
    rows.OVERLAY_TITLES.addonWindows = "Addon windows"
    InstallActionRoutes(mod)
end

-- Called by SkinningRegistry.lua with the registered spec.
function Editor.Register(spec)
    local mod = P.EditorRegistry.Module(ID)
    mod.spec = spec
    local _, registered = P.EditorShell.Register(ID, spec, Adapter(mod))
    Install(registered)
    return registered
end

------------------------------------------------------------------ search
-- One sidebar row per page button (the registry's action table), with the
-- built button's identity, so a hit lands on it; rows already listed stay single.
-- The maintenance actions have rows of their own (P.SkinSearchRows, also while
-- the Skin addon is off); the Colors chip is no button.
local OWN_ROWS = { colors = true, ["maintenance.saveSetup"] = true, ["maintenance.restoreChatColors"] = true,
    ["maintenance.refresh"] = true }
local function AppendActionRows(mod, rows, checkpoint)
    local listed = {}
    for _, row in ipairs(rows) do if row.controlId then listed[row.controlId] = true end end
    local ctx = { searchRows = rows, searchCheckpoint = checkpoint }
    for _, action in ipairs(mod.spec.actions and mod.spec.actions() or {}) do
        local part = not OWN_ROWS[action[2]] and mod.registry.Part(action[1])
        local section = part and (action[5] or Editors.ActionRows[part.key] and Editors.LinkSection(mod, part, action[4]))
        local meta = section and P.Meta(mod.page, "skin", action[2], "action", section)
        if meta and not listed[meta.controlId] then
            listed[meta.controlId] = true
            P.SkinSearchButton(ctx, nil, action[3], 0, 0, 0, nil, nil, meta)
        end
    end
end

-- MSUF's sidebar rows of every Skinning setting and part (Appearance.lua's
-- P.SkinSearchRows): from the registry, before the engine loads.
-- The rows keep the page's identities: module "skin" (MSUF's search gates
-- them like every Skinning row) and msufsuite.skin.<path> / msufsuite.bnetToast.
-- <rule>, the identity of the built control, so a hit and an old favourite land on it. A position the
-- preview edits (no row in the list) says in the hit where it is set.
local function PositionHelp(mod, key)
    local record = key and mod.registry.Setting(key)
    if record and record.editMode then return Tr("Set in the preview or in Edit Mode.") end
end

function Editor.AppendSearchRows(rows, checkpoint)
    local mod = P.EditorRegistry.Module(ID)
    if not mod.searchHost then return end
    local first = #rows + 1
    mod.searchHost.AppendRows(rows, { key = mod.page }, { id = ID, title = "Skinning" }, checkpoint)
    local keys = {}
    for _, entry in ipairs(mod.search.AllEntries()) do keys[entry.sectionId .. "" .. entry.label] = entry.key end
    for index = first, #rows do
        local row = rows[index]
        local key = row.kind ~= "section" and keys[(row.sectionId or "") .. "" .. (row.label or "")]
        local store, path = (key or ""):match("^(%a+):(.+)$")
        row.suiteModuleId = "skin"
        if store == "skin" or store == TOAST then
            row.settingKey = "msufsuite." .. store .. "." .. path
            row.searchSourceLabel = nil
        end
        if store == TOAST then row.suiteModuleId = TOAST end
        row.help = PositionHelp(mod, key) or row.help
    end
    AppendActionRows(mod, rows, checkpoint)
end

------------------------------------------------------------------ page
local function Preview(ctx, skin)
    return function(ui, parent)
        local holder = CreateFrame("Frame", nil, parent)
        local preview = P.BuildSkinPreview(ctx, holder, skin, function(section) return section:GetWidth() or 0 end)
        ui.skinPreview = preview
        P.SkinningLooks.Prepare(ui)
        if preview then
            preview.onHeight = function(height) P.EditorShell.PreviewHeight(ui, height) end
            P.SkinningPreviewGrips.Attach(ui, preview, holder)
            -- A click in the preview selects the part in the shell (the
            -- clicked element keeps the outline and the grips). Clicking the
            -- window frame or surface on Style also offers the choice picker.
            preview.OnSelect = function(id, _, frame, mouseButton)
                local spec = P.SkinningPreviewMeta.handles[id]
                if not spec then return false end
                local mod = P.EditorRegistry.Module(ID)
                local target = id == "addonLook" and preview.stagePart or spec.part
                ui.previewPick, ui.previewPickFrame = id, frame
                mod.nav.SelectPart(target)
                if preview.selected ~= id then preview.Select(id, frame) end
                RefreshGrips(ui)
                if (id == "shell" or id == "panel") and mouseButton ~= nil then
                    P.SkinningPreviewGrips.OpenStylePicker(ui, preview, id, frame)
                end
                return true
            end
            preview.OnContext = function(id, frame)
                return P.SkinningPreviewGrips.OpenStylePicker(ui, preview, id, frame)
            end
        end
        return { frame = holder }
    end
end

-- The page build (Appearance.lua, engine loaded): the shell with the preview.
function Editor.Build(ctx, skin)
    local mod = P.EditorRegistry.Module(ID)
    mod.scope = mod.scope or "style"
    local ui = P.EditorShell.Attach(ctx, { module = ID, title = "Skinning", preview = Preview(ctx, skin),
        actions = P.SkinningLooks.Tabs, room = function() return 24 end })
    Sync(mod, ui)
    P.SkinningLooks.Attach(ctx, ui, skin)
    return ui
end
