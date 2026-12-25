local _, P = ...
-- The Minimap page's editor adapter (Suite pattern v2, Menu/EditorShell.lua):
-- the hooks the shared editor asks about the minimap. It joins at load with
-- the registry (MinimapRegistry.lua), so both searches find every setting
-- before the page opens. The preview (MinimapPreview.lua) is the page's
-- right column; its handles are the registry parts' `handles`.
--   SelectInPreview / Select / CurrentPart / Hover  the preview selection (Select: and the view onto the part)
--   GroupHandle / IsMarked                          the parts list's Shift-click into the group (Menu/PreviewGroup.lua)
--   LayerOptions, OpenLayer                         the Layer chip's layer (MSUF's overview; the Suite's menu on an older host)
--   Blocker / ReasonText                            what keeps a part off
--   PartLabel                                       "· Suite" on the part the Suite adds
--   Outline                                         the Outline chip (border)
--   Editors / BasicsRows / Overlays                 preset tiles, icon skin status,
--                                                   text style copy, the expansion
--                                                   button's right-click menu (another catalog module),
--                                                   the kept and hidden addon buttons, the merged
--                                                   rows (Pages/MergedRows.lua)
--   WritePresence / PresenceOn / RowShown           the list switch of a part with a "Show as"
--                                                   choice and of the shadow; rows that come and go with a value
-- Nothing here runs per frame: every hook answers a click, a write or a build.
local M, Tr = P.M, P.Tr
local MR = P.MergedRows
local ID, PAGE = "minimap", "suite_minimap"
local QOL, PORTALS = "mapLandingShortcuts", "dungeonPortals"
local Adapter = {}
P.MinimapAdapter = Adapter

function Adapter.Proxy(proxy, rule)
    if rule.key == "elementRow" then proxy.label = "Placement" end
    if rule.key == "trackingMouseover" then proxy.label = "On mouseover" end
end

------------------------------------------------------------------ parts and handles
local function Module() return P.EditorRegistry.Module(ID) end
local function Registry() return Module().registry end

-- Preview handle id -> part key, from the registry parts' handles.
local handleParts
local function PartOfHandle(handleKey)
    if not handleParts then
        handleParts = {}
        for _, part in ipairs(Registry().Parts()) do
            for _, handle in ipairs(part.handles) do handleParts[handle] = part.key end
        end
    end
    return handleParts[handleKey]
end
Adapter.PartOfHandle = PartOfHandle

local function Preview(ui) return ui and ui.minimapPreview end

-- The size entry of a preview handle that edits `key` (MinimapPreviewMeta), when it applies now.
local function SizeEntry(handleKey, key)
    local meta = P.MinimapPreviewMeta.HANDLES[handleKey]
    local display = tostring(P.Get(ID, "infoWeatherDisplay") or "")
    for _, entry in ipairs(meta and meta.resize or {}) do
        if entry[2] == key and (not entry.display or entry.display:find(display, 1, true)) then return entry, meta end
    end
end

-- The shown preview handle of a part: the one that moves or sizes the setting key, else its first shown handle.
function Adapter.HandleFor(preview, partKey, key)
    local first
    for _, handle in ipairs(preview.handles or {}) do
        if PartOfHandle(handle.previewKey) == partKey and handle:IsShown() then
            if not key then return handle end
            local xKey, yKey = P.MinimapPreviewData.OffsetKeys(handle.previewKey)
            if key == xKey or key == yKey or SizeEntry(handle.previewKey, key) then return handle end
            first = first or handle
        end
    end
    return first
end

-- Every shown preview handle of a part: the zoom onto the part frames them together (the artwork's four edges are its ring).
local function ShownHandles(preview, part)
    local shown = {}
    for _, handle in ipairs(preview.handles or {}) do
        if PartOfHandle(handle.previewKey) == part.key and handle:IsShown() then shown[#shown + 1] = handle end
    end
    return shown
end

-- A size the preview edits in one sample only (the mouseover size): that sample shows first.
local function ShowSample(preview, part, key)
    for _, handleKey in ipairs(part.handles or {}) do
        local entry, meta = SizeEntry(handleKey, key)
        local sampled = false
        for _, each in ipairs(meta and meta.resize or {}) do sampled = sampled or each.sample ~= nil end
        if entry and sampled then return P.MinimapPreviewExtras.SetSample(preview, entry.sample or "default") end
    end
end

-- A geometry setting: select its element in the preview and light the exact field.
function Adapter.SelectInPreview(partKey, key, ui)
    ui = ui or Module().nav.ui
    local preview, part = Preview(ui), Registry().Part(partKey)
    if not (preview and part) or P.Combat() then return false end
    if key then ShowSample(preview, part, key) end
    local handle = Adapter.HandleFor(preview, part.key, key)
    if not handle then return false end
    preview.SelectElement(handle, nil, true)
    local xKey, yKey = P.MinimapPreviewData.OffsetKeys(handle.previewKey)
    local selection = preview.selection
    if selection and key and key == xKey then return P.PreviewFields.FocusAxis(selection.axisX) end
    if selection and key and key == yKey then return P.PreviewFields.FocusAxis(selection.axisY) end
    if key and preview.fields then preview.fields:FocusField(key) end
    return true
end

local screenAnchor = { { id = "screenAnchor", label = "Screen anchor",
    click = function() Module().nav.SelectPart("anchor", { view = true }) end } }
function Adapter.Actions(part)
    if part.key == "map" then return screenAnchor end
end

-- Keep the map's position fields active while choosing its screen anchor.
function Adapter.GroupHandle(ui, partKey)
    local preview = Preview(ui)
    if preview then return preview.kit, Adapter.HandleFor(preview, partKey) end
end

-- A part with several elements (the zoom buttons) is marked while any of them is in the group.
function Adapter.IsMarked(ui, def)
    local preview = Preview(ui)
    local group = preview and preview.kit.group
    if not group then return false end
    for handle in pairs(group) do
        if PartOfHandle(handle.previewKey) == def.key then return true end
    end
    return false
end

local DRAWN_BY = { shadow = "border", anchor = "map" }

-- A list click or a search hit: the part's element is selected in the preview
-- when it is drawn (the shell then shows the part in the inspector). A part with
-- no element on show names itself in the selection bar (P.NamePreviewPart).
function Adapter.Select(ui, part)
    local preview = Preview(ui)
    if not preview or preview.syncing then return nil end
    preview.kit:Ungroup()
    local own = part.key ~= Module().spec.global
    local handle = own and Adapter.HandleFor(preview, part.key)
    local host = own and not handle and DRAWN_BY[part.key]
    handle = handle or host and Adapter.HandleFor(preview, host)
    local selected = preview.body._selectedHandle
    if handle ~= selected and (handle or selected) then
        preview.syncing = true
        preview.SelectElement(handle, nil, true)
        preview.syncing = nil
    end
    if not handle then
        -- KeepSelection can then attach the fields on the first enable, too.
        preview.suspendedSelection = own and part.handles[1] and part.key or nil
        P.NamePreviewPart(preview.body, Module(), part.key)
    end
    return nil
end

-- The page tabs (MinimapLooks.lua): every home is on the Minimap tab, so a pick from the list, the preview, Open
-- settings or the search leaves Looks first (EditorHomesList.ShowTab).
function Adapter.HomesTab(ui) return P.MinimapLooks.Tab(ui) end
function Adapter.SetHomesTab(ui, tab) P.MinimapLooks.Show(ui, tab) end

-- The view onto a list pick or a search hit (EditorNav opts.view), part nil: the whole minimap (MinimapPreview Focus).
function Adapter.Focus(ui, part)
    local preview = Preview(ui)
    if part and part.key == "anchor" then part = Registry().Part("map") end
    if preview then preview.Focus(part and part.key, part and ShownHandles(preview, part)) end
end

-- What the inspector shows: the part the shell selected (the preview follows it).
function Adapter.CurrentPart(ui)
    local key = ui.inspectedKey
    local part = key and Registry().Part(key)
    return part and part.key or nil
end

-- Hovering a list row outlines its element in the preview.
function Adapter.Hover(ui, partKey, entering)
    local preview, part = Preview(ui), Registry().Part(partKey)
    local handle = preview and part and Adapter.HandleFor(preview, part.key)
    if handle and handle._hoverFill then handle._hoverFill:SetShown(entering == true) end
end

-- The inspector's Layer chip selected the part's element: MSUF's layer overview opens for it (EditorChips;
-- MinimapPreviewTools names the layer; an older host gets the Suite's own layer menu at the chip).
function Adapter.LayerOptions(ui)
    local preview = Preview(ui) or Preview(Module().nav.ui)
    return preview and P.MinimapPreviewTools.LayerOptions(preview) or nil
end

function Adapter.OpenLayer(ui, anchor)
    local preview = Preview(ui) or Preview(Module().nav.ui)
    return preview ~= nil and P.MinimapPreviewTools.OpenLayer(preview, anchor) or false
end

------------------------------------------------------------------ list state
-- The old element keys the preview data and the blockers use.
local ELEMENT_OF = { artwork = "ornament", plate = "backdrop" }
-- A part that holds two elements ("Show as"): the switch that puts the second on, the second element, the first.
local MERGED = { calendar = { "infoCalendarDay", "calendarDay", "calendar" },
    difficulty = { "infoDifficulty", "difficultyText", "difficulty" },
    queueStatus = { "dungeonButton", "dungeon", "queueStatus" }, drawer = { "collectButtons", "addons", "compartment" } }

-- The preview element a part shows now.
local function ElementKey(part)
    local merged = MERGED[part.key]
    if merged then return P.Get(ID, merged[1]) and merged[2] or merged[3] end
    return ELEMENT_OF[part.key] or part.key
end

-- What keeps a part off besides its own switch: another setting, a moved
-- element (drawer, group finder) or an addon collector.
function Adapter.Blocker(_, part)
    local Elements = P.MinimapElements
    local def = Elements and Elements.BY_KEY[ElementKey(part)]
    if not def or not Elements.Applies(nil, def) then return nil end
    return Elements.Blocker(nil, def)
end

function Adapter.ReasonText(reason) return P.MinimapElements.ReasonText(reason) end

-- The part the Suite adds itself (owner 2026-12-11): its name ends in "· Suite".
function Adapter.PartLabel(part)
    if part.key == "map" then return "Map size & shape" end
    if part.key == "location" then return "Zone name" end
    if part.key == "dayNight" then return "Day and night" end
    if part.key == "specialization" then return Tr("%s · Suite", true):format(Tr(part.label)) end
end

------------------------------------------------------------------ list switches
-- One switch for the existing secure flyout. Hiding it leaves group suggestions alone.
function Adapter.PortalsOn()
    return P.Get(PORTALS, "enabled") == true and P.Get(PORTALS, "showMinimap") == true
end
function Adapter.PresenceKey(part)
    if part.key == "portals" and P.Available(PORTALS) then
        return "dungeonPortals:showMinimap", P.catalog[PORTALS].rules.showMinimap
    end
end
function Adapter.Presence(part)
    if part.key == "portals" then return Adapter.PortalsOn() end
end

-- Off remembers every switch of a "Show as" choice, including the native button behind a selected text.
local lastChoice = setmetatable({}, { __mode = "k" })
function Adapter.WritePresence(part, _, on, keys)
    if part.key == "portals" then
        if not P.Available(PORTALS) then return false end
        if on then return P.SetMany(PORTALS, { enabled = true, showMinimap = true }) end
        return P.Set(PORTALS, "showMinimap", false)
    end
    -- The shadow's switch keeps its size when off; on gives a shadow of size 0 a visible size.
    if part.key == "shadow" then
        if not on then return P.Set(ID, "shadowShown", false) end
        return P.SetMany(ID, { shadowShown = true, shadowSize = P.MinimapElements.ShadowOnSize(P.S.Config(ID)) })
    end
    local record = keys[1] and Registry().Setting(keys[1])
    if not (record and record.choices) then return nil end
    local profile = P.Suite.DB
    local remembered = lastChoice[profile]
    if not remembered then
        remembered = {}
        lastChoice[profile] = remembered
    end
    if on and remembered[part.key] then return P.SetMany(ID, remembered[part.key]) end
    local written = {}
    for _, key in ipairs(keys) do written[key] = false end
    if on then
        local choice = record.choices[1]
        for position = 2, #choice do written[keys[position - 1]] = choice[position] end
    else
        local previous = {}
        for _, key in ipairs(keys) do previous[key] = P.Get(ID, key) end
        remembered[part.key] = previous
    end
    return P.SetMany(ID, written)
end
Adapter.RowShown = MR.RowShown(ID)

-- The shadow's switch reads off at size 0 (MinimapElements.Presence).
function Adapter.PresenceOn(key)
    if key == "shadowShown" then return P.Get(ID, key) ~= false and (P.Get(ID, "shadowSize") or 0) > 0 end
end

------------------------------------------------------------------ chips
-- One focus per part: the overview it opens also lists the outer frame's size.
local OUTLINE = { border = "borderSize" }
function Adapter.Outline(part) return OUTLINE[part.key] end

------------------------------------------------------------------ search words
-- Extra words a part is found by (English; labels match translated).
local WORDS = {
    map = "minimap size shape square circle opacity visibility rotate arrow you marker position north compass",
    border = "outline frame rim edge color", shadow = "drop shade outer", artwork = "decorative border frame ring art",
    glow = "light halo outer", plate = "plate background backdrop", clock = "time hour date",
    fps = "frames per second performance", latency = "ping ms lag", coordinates = "position location x y",
    durability = "armor repair gear", location = "zone subzone place area", weather = "climate forecast",
    tracking = "tracking menu", calendar = "date events day number text button", mail = "post inbox",
    crafting = "orders work order", difficulty = "instance flag heroic mythic dungeon raid text icon",
    externalEvent = "event banner", queueStatus = "queue eye lfg group finder button dungeon",
    zoom = "plus minus buttons scroll", folio = "expansion landing omnium shortcuts great vault journal map page",
    drawer = "drawer libdbicon collect addons compartment launchers",
    portals = "dungeon portals teleport mythic+ season",
    specialization = "spec loot menu",
}
function Adapter.Words(partKey) return WORDS[partKey] end

------------------------------------------------------------------ editors
-- Text tiles and clock choices share the normal picker and its setting bindings.
local TEXT_SAMPLES = { clock = "21:47", location = "Dornogal", coordinates = "48.2, 61.7", fps = "144 FPS",
    latency = "23 ms", durability = "86%", weather = "Rain", dayNight = "Night" }
local TIMES = { "21:47", "22:47", "21:47\n22:47" }

local function Sample(tile, text)
    local label = P.HM.GetControlLabel(tile)
    if label then
        label:ClearAllPoints()
        label:SetPoint("BOTTOM", tile, "BOTTOM", 0, 5)
    end
    local sample = P.T.Font(tile, "GameFontHighlightSmall", text, P.T.colors.text)
    sample:SetPoint("TOP", tile, "TOP", 0, -5)
    return sample
end

local baseTiles
local function ClockTiles(env, row, spec)
    local height = baseTiles(env, row, spec)
    local first = row.widgets[1]
    local original, needed = first:GetHeight(), 64
    for _, tile in ipairs(row.widgets) do
        tile.timeSample = Sample(tile, TIMES[tile.values.infoClockSource])
        local label = P.HM.GetControlLabel(tile)
        needed = math.max(needed, math.ceil(tile.timeSample:GetStringHeight() + (label and label:GetStringHeight() or 0)) + 16)
    end
    for _, tile in ipairs(row.widgets) do tile:SetHeight(needed) end
    return height - (needed - original)
end

local function TextSample(tile)
    local sample = P.T.Font(tile, "GameFontHighlightSmall", TEXT_SAMPLES[tile.part.key], P.T.colors.text)
    sample:SetPoint("TOPLEFT", tile, "TOPLEFT", 4, -6)
    sample:SetWidth(tile:GetWidth() - tile.tick:GetWidth() - 12)
    sample:SetJustifyH("CENTER")
    tile.textSample = sample
    return math.max(28, math.ceil(sample:GetStringHeight()) + 10)
end

function Adapter.PickerRow(mod, env, row, spec)
    if spec.home.key ~= "texts" then return P.EditorHomesList.PickerRow(mod, env, row, spec) end
    if not baseTiles then
        baseTiles = mod.rows.EDITORS.homeTiles
        mod.rows.EDITORS.homeTiles = ClockTiles
    end
    return P.EditorHomesList.PickerRow(mod, env, row, spec, TextSample)
end

-- Both buttons edit the original QoL settings, including their undo history.
local function QolRule(key)
    if type(key) ~= "string" then return end
    local id, name = key:match("^(%w+):(%w+)$")
    if id ~= QOL and id ~= PORTALS then return end
    local module = P.catalog[id]
    local rule = module and module.rules[name]
    if rule and name == "enabled" then rule = setmetatable({ label = module.title }, { __index = rule }) end
    return rule, id
end

-- Both searches find the shortcuts' settings by their module's labels (they
-- have no minimap rule); a hit naming the module's own setting key lands on
-- the same row.
Adapter.HostLabels = setmetatable({}, { __index = function(_, key)
    local rule = QolRule(key)
    return rule and not rule.hidden and rule.label or nil
end })
function Adapter.HostAvailable(key)
    local rule, id = QolRule(key)
    return rule ~= nil and P.Available(id) == true
end
function Adapter.TargetKey(target)
    if type(target.settingKey) ~= "string" then return end
    local id, name = target.settingKey:match("^msufsuite%.(%w+)%.(%w+)$")
    local key = id and id .. ":" .. name
    return key and Registry().Setting(key) and key or nil
end

local function QolRow(env, row, spec)
    local rule, id = QolRule(spec.keys[1])
    if not rule then return 0 end
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, id, { rule }, 0, env.controlWidth, nil, env.sectionId, 1)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    if id == PORTALS and rule.key == "portalSet" then
        local button = P.T.Button(row.frame, "Choose dungeon portals", env.controlWidth - 16, 24)
        button:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16, y)
        button:SetScript("OnClick", function(self)
            if P.RuleEnabled(PORTALS, rule) then P.DungeonPortalMenu(self) end
        end)
        P.M.TrackRefresh(env.ctx, function()
            P.W.SetControlEnabled(button, P.RuleEnabled(PORTALS, rule) == true)
        end)
        row.widgets[#row.widgets + 1] = button
        y = y - 30
    end
    return y
end

-- The Basics row of one right-click menu setting (a rule row of its module).
local function QolBasics(key, record)
    local rule, id = QolRule(key)
    local group = record.group
    return { rule and P.Available(id) and P.RuleRow(PAGE, id, rule, nil, Module().prefix .. group.part.key .. "_" .. group.id) or nil }
end
Adapter.BasicsRows = { qolRule = QolBasics }

-- The minimap's rows for settings with an editor of their own (MinimapEditors.lua).
local function Editor(id)
    return function(env, row, spec) return P.MinimapEditors[id](env, row, spec) end
end
Adapter.Editors = { qolRule = QolRow, presetTiles = Editor("presetTiles"), iconSkinStatus = Editor("iconSkinStatus"),
    textStyle = Editor("textStyle") }
for id, build in pairs(MR.Editors) do Adapter.Editors[id] = build end
Adapter.Overlays = { keptButtons = function(...) return P.MinimapEditors.keptButtons(...) end }
