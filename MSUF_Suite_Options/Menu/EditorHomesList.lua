local _, P = ...
-- The parts list of a homes page (EditorHomes.lua): one row per home with its grey sub-line and the switch
-- of its `switch` part (the page's own parts model answers for it) or how many of its parts are on. No folding
-- groups, All | On filter or pinned row. adapter.HomesDimmed = { title, Key(ui, home, scope) -> the
-- setting that keeps the home off now }: those homes list below a line with the title, muted and clickable.
-- adapter.HomesTab(ui) / SetHomesTab(ui, tab): a home with data tab = id lists only on that page tab; a jump to
-- a part of another tab switches first. Also the picker tiles of a picker home and the accordion headings
-- (a switch or the first row's value in grey, the ::: of the section's colors).
local M, T, Tr = P.M, P.T, P.Tr
local List = P.ElementList
local HomesList = {}
P.EditorHomesList = HomesList
local TILE_H, TILE_GAP, TICK = 32, 6, 14
local MAIN, DIM = "homes", "dimmed"

-- Only remeasure on a layout change. Keep the full translation for wider rows.
function HomesList.PlaceSubtitle(row, width, rowWidth)
    local font, text = row.sub, row.subText
    local measure = font.GetUnboundedStringWidth or font.GetStringWidth
    local wrap = rowWidth >= 190
    font:SetWordWrap(wrap)
    font:SetWidth(width)
    P.SetTranslatedText(font, text)
    if wrap then return end
    if measure(font) <= width then return end
    local low, high, best = 0, #text - 1, ""
    while low <= high do
        local mid = math.floor((low + high) / 2)
        local cut = mid
        -- Back up to a UTF-8 character boundary.
        while cut > 0 and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do cut = cut - 1 end
        local candidate = text:sub(1, cut) .. "..."
        P.SetTranslatedText(font, candidate)
        if measure(font) <= width then
            best, low = candidate, mid + 1
        else
            high = mid - 1
        end
    end
    P.SetTranslatedText(font, best)
end

-- A home's symbol (Defs) before its name, as MSUF 8.0's parts lists draw it (PartSymbols; an older core has none: no symbol),
-- on a frame of its own on the name's line, which the row mutes (ElementList PaintSelection). The name moves right by its room.
local SYMBOL_ROOM, SYMBOL_X = 30, -18
local function Symbol(row, key)
    local symbols = key and M.PartSymbols
    if not (symbols and symbols.byKey[key]) then return end
    row.symbol = P.Suite.PixelLayoutRegion(CreateFrame("Frame", nil, row))
    row.symbol:SetAllPoints(row.text)
    symbols.Paint(row.symbol, key, SYMBOL_X)
    row.labelLeft, row.labelInset = row.labelLeft + SYMBOL_ROOM, row.labelInset + SYMBOL_ROOM
end

function List.RowDetail(row, def, base, extra)
    Symbol(row, def.symbol)
    if def.sub and T.editorType and def.sub ~= "All plates" then
        row.detail = Tr(def.sub)
    elseif def.sub then
        row.sub = T.Font(row, "GameFontDisableSmall", "", T.colors.muted, "control")
        row.subText = Tr(def.sub)
        row.sub:SetJustifyH("LEFT")
        row.sub:SetWordWrap(false)
        row.baseHeight = base + extra
        if def.quiet then row.text:SetFontObject("GameFontNormalLarge") end
    end
end

function List.SelectionStripe(row, r, g, b, selected)
    if not T.editorType then return end
    if selected and not row.stripe then
        local stripe = row:CreateTexture(nil, "ARTWORK")
        stripe:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        stripe:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        stripe:SetWidth(3)
        row.stripe = stripe
    end
    if not row.stripe then return end
    if selected then row.stripe:SetColorTexture(r, g, b, 1) end
    row.stripe:SetShown(selected)
end

function HomesList.StyleCrumbs(crumbs, parent)
    if T.editorType then
        for index = 2, 3 do
            local crumb = crumbs[index]
            local current = index == (parent and 3 or 2)
            if crumb.current ~= current then
                crumb.current = current
                crumb:SetHeight(current and 28 or 20)
                T.ApplyMenuFont(crumb.text, nil, current and "editorTitle" or "card")
            end
        end
    end
end

local function Scope(mod) return P.EditorRegistry.Scope(mod) or "all" end

-- The setting that keeps the home off on this scope (adapter.HomesDimmed), or nil.
local function Dimmed(mod, ui, home)
    local dim = mod.adapter.HomesDimmed
    return dim and dim.Key(ui, home, Scope(mod)) or nil
end

-- Whether the home lists on the page tab that shows (a home without data tab lists on every tab).
function HomesList.OnTab(mod, ui, home)
    local tab = mod.adapter.HomesTab
    return home.tab == nil or tab == nil or tab(ui) == home.tab
end
local OnTab = HomesList.OnTab

-- Opens the page tab of a part's home, or of `home` (a setting placed in another home), when another tab shows
-- (adapter.SetHomesTab; also away from a page tab that is not a homes tab, like a Looks tab).
function HomesList.ShowTab(mod, ui, part, home)
    local homes = P.EditorHomes.Of(mod)
    home = home or homes and part and homes.HomeOf(part)
    local set = mod.adapter.SetHomesTab
    if home and home.tab and set and not OnTab(mod, ui, home) then set(ui, home.tab) end
end

-- Whether a home shows a row, tile or editor on a scope, its list switch included (its plans are cached): a home
-- without is not listed there.
function HomesList.Shows(mod, home, scope, variant)
    if #mod.homes.PartsOn(home, scope) == 0 then return false end
    local switch = home.switch and mod.registry.Part(home.switch)
    if switch and mod.registry.HasScope(switch.applies, scope) and #mod.registry.PresenceFor(switch, scope) > 0 then
        return true
    end
    for _, group in ipairs(mod.homes.Sections(home.panel, scope, variant)) do
        if group.id ~= "picker" and (#group.plan > 0 or group.dotColors or group.headed) then return true end
    end
    return false
end

local function Applies(mod, ui, home)
    return OnTab(mod, ui, home) and HomesList.Shows(mod, home, Scope(mod), mod.rows.SuiteFont())
end

-- The part a click on the home selects: the one in focus when it is in the home, else the home's switch part,
-- else its first part on the scope.
local function FocusPart(mod, ui, home)
    local current = mod.inspector.Part(ui)
    if current and mod.homes.HomeOf(current) == home and not home.picker then return current end
    local parts = mod.homes.PartsOn(home, Scope(mod))
    local switch = home.switch and mod.registry.Part(home.switch)
    if switch and mod.registry.HasScope(switch.applies, Scope(mod)) then return switch end
    if home.picker and current and mod.homes.HomeOf(current) == home then return current end
    return parts[1]
end
HomesList.FocusPart = FocusPart

-- The row's grey text: the value of the home's `value` setting, else "N on" (how many of its parts with a switch are
-- on), nothing where no part has one.
local function CountText(mod, home)
    if mod.adapter.HomeSummary then
        local text = mod.adapter.HomeSummary(home)
        if text then return text end
    end
    local scope, count, switches = Scope(mod), 0, false
    local summarize = mod.adapter.HomeValue
    local value = summarize and summarize(home, scope)
    if value then return value end
    local key = home.value and mod.homes.KeyOn(home, home.value, scope)
    if key then return mod.rows.Format(key) end
    for _, part in ipairs(mod.homes.PartsOn(home, scope)) do
        if mod.homes.HomeOf(part) == home and #mod.registry.PresenceFor(part, scope) > 0 then
            switches = true
            if select(2, mod.rows.Presence(part, scope)) == true then count = count + 1 end
        end
    end
    return switches and Tr("%d on"):format(count) or ""
end

local function BaseDefs(base)
    local byKey = {}
    for _, def in ipairs(base.LIST or {}) do byKey[def.key] = def end
    if base.GLOBAL then byKey[base.GLOBAL.key] = base.GLOBAL end
    return byKey
end

local function Defs(mod, base)
    local list, byKey, data = {}, BaseDefs(base), mod.homes.Data()
    local symbols, ofHome = M.PartSymbols, data.symbols or {}
    -- The page's own symbols join MSUF 8.0's under names no MSUF page uses: a core symbol is never replaced.
    for key, pieces in pairs(symbols and data.ownSymbols or {}) do symbols.byKey[key] = symbols.byKey[key] or pieces end
    for _, home in ipairs(mod.homes.List()) do
        -- A list shortcut toggles one part without disabling independent sections in the same home.
        local switch = home.switch or home.def.listSwitch
        local own = switch and byKey[switch]
        local key = own and switch or "home:" .. home.key
        list[#list + 1] = { key = key, group = MAIN, home = home, quiet = mod.adapter.simpleParts, base = own, label = home.label, sub = home.sub,
            symbol = ofHome[home.key] }
        if mod.adapter.HomesDimmed then
            list[#list + 1] = { key = key .. ":dim", group = DIM, home = home, dim = true, label = home.label, symbol = ofHome[home.key] }
        end
    end
    return list
end

local function SharedLink(mod, home)
    return home.sharedScope and #mod.homes.PartsOn(home, Scope(mod)) == 0
end

-- Only a jump from a local row creates a return destination. Keep it with
-- that copy of the list and discard it as soon as the user changes scope.
local function BackLink(mod, panel)
    local origin, link = panel.sharedOrigin, panel.sharedBack
    if not origin then return end
    if Scope(mod) ~= origin.target then
        panel.sharedOrigin = nil
        if link then
            link:Hide()
            panel.title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)
        end
        return
    end
    if not link then
        link = P.Suite.PixelLayoutRegion(CreateFrame("Button", nil, panel))
        panel.sharedBack = link
        link:SetHeight(26)
        link.label = T.Font(link, "GameFontHighlightSmall", "", List.Accent(), "control")
        link.label:SetAllPoints()
        link.label:SetJustifyH("RIGHT")
        link.label:SetWordWrap(false)
        P.HM.SkipHistoryCheckpoint(link)
        P.HM.ExcludeFromSearch(link, panel)
        link:SetScript("OnClick", function()
            local back = panel.sharedOrigin
            if not back or P.Combat() then return end
            if mod.nav.SelectPart(back.part, { kind = back.scope, tab = back.tab, listHome = back.home, view = true }) then
                BackLink(mod, panel)
                List.Scroll(panel, back.offset)
                List.FocusKeys(panel)
            end
        end)
        M.AddTooltip(link, function() return panel.sharedOrigin and panel.sharedOrigin.title end)
    end
    if link.origin == origin and link.available == panel:GetWidth() then return end
    link.origin, link.available = origin, panel:GetWidth()
    P.SetTranslatedText(link.label, "‹ " .. origin.title)
    local measure = link.label.GetUnboundedStringWidth or link.label.GetStringWidth
    local width = math.min(math.ceil(measure(link.label)) + 6, math.max(32, panel:GetWidth() * 0.45))
    link:SetWidth(width)
    panel.title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -width - 14, -8)
    link:SetPoint("RIGHT", panel, "TOPRIGHT", -8, -8 - panel.title:GetHeight() / 2)
    link:Show()
end

local function Bound(mod, base, model)
    function model.BackLink(panel) BackLink(mod, panel) end
    function model.Applies(ui, def)
        if SharedLink(mod, def.home) then return not def.dim and OnTab(mod, ui, def.home) end
        if not Applies(mod, ui, def.home) then return false end
        return (Dimmed(mod, ui, def.home) ~= nil) == (def.dim == true)
    end
    function model.Presence(ui, def)
        if SharedLink(mod, def.home) then return end
        if def.base then return base.Presence(ui, def.base) end
    end
    function model.On(ui, def, key, on)
        if def.dim then return false, Dimmed(mod, ui, def.home) end
        if def.base then return base.On(ui, def.base, key, on) end
        return true
    end
    function model.Blocker(ui, def) return def.base and base.Blocker(ui, def.base) or nil end
    function model.Locked(ui, def, ...) return def.base and base.Locked(ui, def.base, ...) or nil end
    function model.SetPresence(ui, def, on)
        if not def.base then return false end
        local label = P.SwitchStepLabel(def.label, on, mod.adapter.tabLabel or mod.search.KindLabel(Scope(mod)))
        return P.WithHistory(label, "suite:" .. mod.id .. "." .. def.key, function()
            return base.SetPresence(ui, def.base, on)
        end, "provider:MSUF_Suite")
    end
    -- A dimmed home shows no switch (greyed like the picture); a quiet row has none either.
    function model.Control(def)
        if def.quiet and not def.base then return nil end
        return not def.dim and "switch" or nil
    end
    local presenceLabel = base.PresenceLabel or function() end
    function model.PresenceLabel(ui, def)
        if SharedLink(mod, def.home) then return Tr(def.home.def.sharedLabel or "Shared"), true end
        if def.base then return presenceLabel(ui, def.base) end
        return CountText(mod, def.home)
    end
    -- A home without a switch part shows the part a click on it opens (FocusPart), as the page's own list entry of that
    -- part where it has one; leaving clears what entering showed.
    local baseDefs = BaseDefs(base)
    function model.Hover(ui, def, entering)
        local target = def.base
        if not target and entering and def.home and not def.dim and not SharedLink(mod, def.home) then
            local part = FocusPart(mod, ui, def.home)
            target = part and (baseDefs[part.key] or part)
        end
        if entering then ui._suiteHomeHover = target
        else target, ui._suiteHomeHover = ui._suiteHomeHover or target, nil end
        local hover = target and base.Hover
        if hover then hover(ui, target, entering) end
    end
end

-- Only the navigation is grouped. The registry still determines the order within each
-- section, the settings, search destinations and preview picks. Unlisted tabs stay flat.
local SECTIONS = {
    nameplates = {
        { title = "Frame", keys = "plate frame" },
        { title = "Bars", keys = "health power classResource cast" },
        { title = "Text", keys = "name healthText powerText forces questProgress" },
        { title = "Auras", keys = "auras buffs" },
        { title = "Indicators", keys = "threat targetArrows focusMarker mouseover targetFocus icons" },
    },
    actionbars = {
        { title = "Layout", keys = "rows shown buttons background sideArt" },
        { title = "Feedback", keys = "highlights cooldowns usable" },
        { title = "Text", keys = "keybind macro count font" },
        { title = "Actions", keys = "paging flyouts special keyAudit autoUprank" },
    },
    cooldownManager = {
        { title = "Layout", keys = "spells rows visibility" },
        { title = "Appearance", keys = "icons cooldown glow timer icon" },
        { title = "Text", keys = "charges number stacks keybind name time" },
        { title = "Alerts", keys = "range aura next buffs pandemic" },
    },
    damageMeter = {
        { title = "Window", keys = "window shown titleBar background clock" },
        { title = "Rows", keys = "bars icons name values" },
        { title = "Details", keys = "detailsClick detailsHover" },
    },
    dataTexts = {
        { title = "Layout", keys = "places bar visibility minimized" },
        { title = "Appearance", keys = "background border accent separators" },
        { title = "Content", keys = "text labels icons dataOptions" },
    },
    xpBar = {
        { title = "Bar", keys = "whole whenShown bar background" },
        { title = "Progress", keys = "level xp percent questXP" },
        { title = "Session", keys = "session rate eta levelTime" },
    },
    announcements = {
        { title = "Banner", keys = "banner artwork frame" },
        { title = "Text", keys = "headline subtitle biome" },
        { title = "Events", keys = "zones quests achievements level scenario events" },
    },
    skinning = {
        { title = "Appearance", keys = "skin colors window material titleButtons grip" },
        { title = "Controls", keys = "buttons menus lists" },
        { title = "Text and icons", keys = "text fonts itemIcons" },
        { title = "Game menu", keys = "microBar microButtons microIcons" },
    },
    bags = {
        { title = "Layout", keys = "window search footer gold" },
        { title = "Organization", keys = "sorting categories pinned recent" },
        { title = "Items", keys = "slots marks reagent bagButtons" },
    },
    chat = {
        { title = "Layout", keys = "window tabs input buttons" },
        { title = "Formatting", keys = "messages time names words" },
        { title = "Activity", keys = "history filters sounds guildCover" },
    },
    objectives = {
        { title = "Frame", keys = "tracker shown heading" },
        { title = "Content", keys = "tracks order items mythic raid" },
        { title = "Text", keys = "titles objectives" },
    },
}

local function GroupHomes(model, sections)
    local byKey = {}
    for i, section in ipairs(sections) do
        local id = "section" .. i
        table.insert(model.GROUPS, i, { id = id, title = section.title, caption = true, section = true })
        for key in section.keys:gmatch("%S+") do byKey[key] = id end
    end
    for _, def in ipairs(model.LIST) do
        local group = byKey[def.home.key]
        if group then
            if not def.dim then def.group = group end
            def.rowHeight = def.quiet and 40 or 33
        end
    end
end


-- The list model of a homes page around the page's parts model `base` (its Presence, On, Locked and SetPresence
-- answer for a home's switch part).
function HomesList.Model(mod, base)
    local dim = mod.adapter.HomesDimmed
    local model = { GROUPS = { { id = MAIN, title = "", bare = true } }, LIST = Defs(mod, base), SEARCH = base.SEARCH,
        OPTIONS = { switches = true, dimOff = true, keyboard = true, noEye = true, titleRole = mod.adapter.titleRole or "card" }, ReasonText = base.ReasonText,
        Enter = base.Enter, Register = base.Register or function() end, Layer = base.Layer, SelectGlobal = base.SelectGlobal,
        parts = base }
    if dim then model.GROUPS[2] = { id = DIM, title = dim.title, caption = true } end
    if SECTIONS[mod.id] then GroupHomes(model, SECTIONS[mod.id]) end
    Bound(mod, base, model)
    local function HomeDef(ui, home)
        local dimmed = home and Dimmed(mod, ui, home) ~= nil
        for _, def in ipairs(model.LIST) do
            if def.home == home and (def.dim == true) == dimmed then return def end
        end
    end
    function model.Current(ui)
        local part = mod.inspector.Part(ui)
        return HomeDef(ui, part and mod.homes.Shown(ui, part))
    end
    -- The row of a part the preview hovers (List.Link): its home's.
    function model.LinkDef(ui, def)
        local part = not def.home and mod.registry.Part(def.key)
        return part and HomeDef(ui, mod.homes.HomeOf(part)) or def
    end
    function model.Inspect(ui, def, show)
        if SharedLink(mod, def.home) then
            local panel, target = ui.elementPanel, def.home.sharedScope
            local scope, part, tab = mod.nav.Current()
            local origin = { scope = scope, part = part, tab = tab, home = ui.homeShown, target = target,
                title = model.Title(), offset = panel.offset or 0 }
            local ok = mod.nav.SelectPart(def.home.parts[1], { kind = target, show = show, view = show })
            if ok then
                panel.sharedOrigin = origin
                BackLink(mod, panel)
            end
            return ok
        end
        local part = FocusPart(mod, ui, def.home)
        if not part then return false end
        -- A home made entirely of settings from other parts (Action Bars > Font)
        -- needs its own list destination even though the preview selects a guest part.
        local listHome = #def.home.parts == 0 and def.home or nil
        return mod.nav.SelectPart(part.key, { show = show, view = show, listHome = listHome })
    end
    function model.Label(def) return def.label end
    -- The list's heading: the shown tab (the scope's label), else the module's title.
    function model.Title()
        local title = mod.adapter.HomesTitle
        if title then return Tr(title()) end
        local labels, scope, catalog = mod.spec.scopeLabels, P.EditorRegistry.Scope(mod), P.catalog[mod.id]
        local label = scope and (type(labels) == "function" and labels(scope) or type(labels) == "table" and labels[scope])
        return Tr(label or mod.adapter.tabLabel or catalog and catalog.title or mod.id)
    end
    function model.RightClickDiffers() return false end
    function model.OpenLayer() end
    return model
end

------------------------------------------------------------------ picker
-- The tiles of a picker home: one per part on the scope, its tick the part's switch; a click on the tile picks
-- the part (its settings show below), a click on the tick switches it.
-- Whether a part's switch settings can be written now: one decides, out of combat, and the module (or the setting a
-- rule waits for) lets it change, as the parts list's switch.
local function Writable(mod, keys)
    if P.Combat() or #keys == 0 then return false end
    local rule = mod.rows.Rule(keys[1])
    return rule ~= nil and P.RuleEnabled(mod.id, rule) == true
end

-- A tile's tick: shown for a part with a switch setting this client keeps, taking clicks while one of them decides
-- now (a gate that does not hold leaves nothing to write). Returns shown, enabled, on.
local function TickState(mod, part, scope)
    local registry, any = mod.registry, false
    for _, key in ipairs(registry.PresenceFor(part, scope)) do
        any = any or not registry.Dropped(key) and mod.rows.Rule(key) ~= nil
    end
    local keys, on = mod.rows.Presence(part, scope)
    -- Hosted switches use another module's rule, just as in EditorShell's parts list.
    if not any and part.presenceKey and mod.adapter.PresenceKey then
        local key, rule = mod.adapter.PresenceKey(part)
        if key == part.presenceKey and rule then return true, P.RuleEnabled(mod.id, rule) == true, on == true end
    end
    return any, any and Writable(mod, keys), on == true
end

local function PaintPick(mod, tile, focus, scope)
    local shown, enabled, on = TickState(mod, tile.part, scope)
    local accent = T.colors.accent or T.colors.text
    tile.fill:SetColorTexture(accent[1], accent[2], accent[3], tile.part == focus and 0.22 or 0)
    if tile.paintArt then tile.paintArt(not shown or on) end
    tile.tick:SetShown(shown)
    List.PaintSwitch(tile.tick, on, enabled)
    return shown
end

local function PlainTileHeight(tile, width, reserveSwitch)
    local scale = TICK / tile.tick:GetHeight()
    tile.tick:SetScale(scale)
    local text = P.HM.GetControlLabel(tile)
    if not text then return TILE_H end
    local room = reserveSwitch and math.ceil(tile.tick:GetWidth() * scale) + TILE_GAP or 0
    text:ClearAllPoints()
    text:SetPoint("LEFT", tile, "LEFT", TILE_GAP, 0)
    text:SetWidth(width - 2 * TILE_GAP - room)
    text:SetWordWrap(true)
    text:SetNonSpaceWrap(true)
    text:SetMaxLines(0)
    text:SetHeight(0)
    return math.ceil(text:GetStringHeight()) + 8
end

local function PickTile(mod, env, row, part, width, art)
    local scope = env.scope
    local title = not mod.adapter.BindPickerLabels and mod.registry.Label(part, scope) or part.label
    local tile = T.Button(row.frame, title, width, TILE_H)
    tile.part = part
    tile.fill = tile:CreateTexture(nil, "BACKGROUND", nil, 2)
    tile.fill:SetAllPoints(tile)
    tile:SetScript("OnClick", function()
        if not P.Combat() then mod.nav.SelectPart(part.key, { view = true }) end
    end)
    local holder = { texts = { presenceTitle = "On", presenceHelp = "Turning it off keeps its settings." }, ui = env.ui,
        model = { Presence = function() return true, select(2, mod.rows.Presence(part, scope)) == true end,
            Locked = function() return not select(2, TickState(mod, part, scope)) or nil end,
            SetPresence = function(_, _, on) return mod.rows.SetPresence(part, scope, on) end } }
    tile.tick = List.Switch(holder, tile, part, art ~= nil)
    if art then
        if mod.adapter.togglePicker then
            P.HM.SkipHistoryCheckpoint(tile)
            tile:SetScript("OnClick", function()
                if P.Combat() then return end
                mod.nav.SelectPart(part.key, { view = true })
                List.TogglePresence(holder, part)
            end)
        end
        local top = art(tile)
        local text = P.HM.GetControlLabel(tile)
        if not text then tile:SetHeight(top + 24) return tile end
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", tile, "TOPLEFT", 5, -top)
        text:SetWidth(width - 10)
        text:SetJustifyH("CENTER")
        text:SetWordWrap(true)
        text:SetMaxLines(0)
        text:SetHeight(0)
        tile:SetHeight(top + math.max(18, math.ceil(text:GetStringHeight())) + 6)
    end
    return tile
end

local function PlaceTiles(tiles, row, columns, width, height)
    for index, tile in ipairs(tiles) do
        tile:SetHeight(height)
        local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
        tile:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16 + column * (width + TILE_GAP), -line * (height + TILE_GAP))
    end
end

function HomesList.PickerRow(mod, env, row, spec, art)
    art = art or mod.adapter.PickerArt
    local parts = {}
    for _, part in ipairs(mod.homes.PartsOn(spec.home, env.scope)) do
        if mod.homes.HomeOf(part) == spec.home then parts[#parts + 1] = part end
    end
    local columns = math.max(1, math.min(3, math.floor((env.controlWidth + TILE_GAP) / 118)))
    local width = math.floor((env.controlWidth - TILE_GAP * (columns - 1)) / columns)
    local tiles, height, bind = {}, TILE_H, mod.adapter.BindPickerLabels
    local initialFocus = env.ui and mod.inspector.Part(env.ui)
    for index, part in ipairs(parts) do
        local tile = PickTile(mod, env, row, part, width, art)
        local shown = PaintPick(mod, tile, initialFocus, env.scope)
        -- A hosted module:setting switch can become available on a repaint of this same row.
        local reserve = shown or mod.adapter.PresenceKey and part.presenceKey and part.presenceKey:find(":", 1, true)
        local needed = art and tile:GetHeight() or PlainTileHeight(tile, width, reserve)
        if bind then tile.pickerHeight = needed end
        height = math.max(height, needed)
        tiles[index], row.widgets[#row.widgets + 1] = tile, tile
    end
    local lines = math.ceil(#parts / columns)
    PlaceTiles(tiles, row, columns, width, height)
    if bind then bind(env, tiles, TILE_H, function(nextHeight)
        if height == nextHeight then return end
        if row.height then row.height = row.height + lines * (nextHeight - height) row.frame:SetHeight(row.height) end
        height = nextHeight
        PlaceTiles(tiles, row, columns, width, height)
    end) end
    local function Paint()
        local focus = env.ui and mod.inspector.Part(env.ui)
        for _, tile in ipairs(tiles) do PaintPick(mod, tile, focus, env.scope) end
    end
    M.TrackRefresh(env.ctx, Paint)
    row.repaint = Paint -- EditorAllSettings also moves the highlight on layout.
    return -(lines * (height + TILE_GAP))
end

------------------------------------------------------------------ headings
-- The part whose own switch `key` is on the scope (its presence setting), or nil.
local function SwitchPart(mod, key, scope)
    local part = mod.registry.PartOf(key)
    for _, other in ipairs(part and mod.registry.PresenceFor(part, scope) or {}) do
        if other == key then return part end
    end
end

-- A setting that is no part's switch: its real row, so the page's own read, write and gate of it hold in the heading too.
local function HeadingRow(mod, header)
    local key = header.homeKey
    if header.homeRowKey ~= key then
        local keyFn, proxy = mod.adapter.KeyFn, mod.rows.Proxy(mod.rows.Rule(key))
        local row = P.RuleRow(mod.page, mod.id, proxy, keyFn)
        row.isEnabled = function() return P.RuleEnabled(mod.id, proxy, keyFn) == true end
        header.homeRow, header.homeRowKey = row, key
    end
    return header.homeRow
end

-- The heading switch's state: a part's switch goes through its presence (both keys of a two-key part, the gate), any
-- other on/off setting through its own row. Returns on, enabled.
local function SwitchState(mod, header)
    if header.homeBlocker then
        header.homeSwitch.reason = header.homeBlocker()
        if header.homeSwitch.reason then return false, false end
    end
    local part, scope = header.homePart, header.homeScope
    if part then
        local keys, on = mod.rows.Presence(part, scope)
        return on == true, Writable(mod, keys)
    end
    local row = HeadingRow(mod, header)
    return row.get() == true, row.isEnabled()
end

local function HeaderSwitch(mod, header, blocker)
    local holder = { texts = { presenceTitle = "On", presenceHelp = "Turns this on or off." }, model = {} }
    holder.model.Presence = function() return header.homeKey, (SwitchState(mod, header)) end
    holder.model.Locked = function() return not select(2, SwitchState(mod, header)) or nil end
    -- A part's switch goes the way its list row went: the page's parts model (it repaints the preview at once).
    holder.model.SetPresence = function(_, _, on)
        local part, ui = header.homePart, mod.nav.ui
        local base = part and P.EditorChips.PartsModel(ui)
        local def = base and base.SetPresence and BaseDefs(base)[part.key]
        local done
        if def then
            done = base.SetPresence(ui, def, on == true)
        elseif part then
            done = mod.rows.SetPresence(part, header.homeScope, on == true)
        else
            HeadingRow(mod, header).set(on == true)
            done = SwitchState(mod, header) == (on == true)
        end
        List.PaintSwitch(header.homeSwitch, SwitchState(mod, header))
        return done
    end
    header.homeSwitch = List.Switch(holder, header, {})
    if blocker then
        header.homeBlocker = blocker
        P.W.WireDisabledReason(header.homeSwitch)
        header.homeSwitch:HookScript("OnHide", P.Suite.Safety.HideOwnedTooltip)
    end
    header.homeSwitch:ClearAllPoints()
    header.homeSwitch:SetPoint("RIGHT", header.count, "RIGHT", 0, 0)
end

-- A home accordion's heading: its switch (a section switch that is a part's switch or an on/off setting; a setting
-- of more choices shows its value), else its first row's value, muted. Returns true when it painted the heading
-- (EditorAllSettings' PaintHeader leaves it then).
function HomesList.PaintHeader(mod, group)
    local registry = group.registry
    if not (registry and registry.section) then return false end
    local header, key, scope = group.header, registry.switchKey, Scope(mod)
    local part = key and SwitchPart(mod, key, scope)
    local rule = key and not part and mod.rows.Rule(key)
    local switch = part ~= nil or rule and type(rule.default) == "boolean" and not rule.choices
    if header.homeSwitch then header.homeSwitch:SetShown(switch == true) end
    if switch then
        if not header.homeSwitch then HeaderSwitch(mod, header, registry.section.switchBlocker) end
        header.homeKey, header.homePart, header.homeScope = key, part, scope
        group.count:SetText("")
        List.PaintSwitch(header.homeSwitch, SwitchState(mod, header))
        return true
    end
    if rule then
        group.count:SetText(mod.rows.Format(key))
        return true
    end
    local text = ""
    if group.style == "fold" and not group.open then
        local spec = group.plan and group.plan[1]
        local first = spec and not spec.editor and spec.keys[1]
        if first and not first:find(".", 1, true) and mod.rows.Rule(first) then text = mod.rows.Format(first) end
    end
    group.count:SetText(text)
    return true
end

------------------------------------------------------------------ colors
-- A section's colors (EditorHomes group.dotColors) behind MSUF's ::: at the right end of its heading: one picker, each
-- color written as its row would (P.RuleRow, adapter.HostColor). A color a showWhen leaves out is not listed; dots
-- with no usable color are greyed, the reason in the tooltip.
local function ColorTargets(mod, colors, scope)
    local targets, shown, keyFn = {}, mod.adapter.RowShown, mod.adapter.KeyFn
    for _, spec in ipairs(colors.specs) do
        local listed = not (shown and shown(spec, scope) == false)
        -- A host color: one target per control (the keys of one spec share it), as its row had.
        for _, target in ipairs(listed and spec.record.color and P.EditorChips.HostTargets(mod, { spec.keys[1] })() or {}) do
            targets[#targets + 1] = target
        end
        for _, key in ipairs(listed and not spec.record.color and spec.keys or {}) do
            local rule = mod.rows.Rule(key)
            local proxy = mod.rows.Proxy(rule)
            proxy.pickerEnabled = function() return P.RuleEnabled(mod.id, rule, keyFn) == true end
            local row = P.RuleRow(mod.page, mod.id, proxy, keyFn, mod.rows.SectionId(spec.part, spec.registryGroup))
            if row and row.get and row.set then
                row.settingKey, row.isEnabled = "msufsuite." .. mod.id .. "." .. key, proxy.pickerEnabled
                targets[#targets + 1] = row
            end
        end
    end
    return targets
end

-- Whether a color of the section can change now; else why not.
local function Usable(mod, colors, scope)
    if P.Combat() then return false, P.StatusLine("combat") end
    local shown, keyFn, why = mod.adapter.RowShown, mod.adapter.KeyFn, nil
    for _, spec in ipairs(colors.specs) do
        local listed = not (shown and shown(spec, scope) == false)
        if listed and spec.record.color then
            local target, reason = mod.adapter.HostColor(spec.keys[1], spec.record)
            if target then return true end
            why = why or reason or Tr("This color is unavailable with the current settings.")
        end
        if not listed then why = why or Tr("Not used with the current settings.") end
        for _, key in ipairs(listed and not spec.record.color and spec.keys or {}) do
            local on, reason = P.RuleEnabled(mod.id, mod.rows.Rule(key), keyFn, true)
            if on then return true end
            why = why or reason
        end
    end
    return false, why
end

local function NewDots(mod, header, dots)
    dots = dots or P.EditorChips.Dots(header, function()
        return dots.greyed and dots.reason or Tr("Open the colors used in this area.")
    end)
    dots:SetScript("OnClick", function(self)
        local group = header.colorGroup
        if P.Combat() or self.greyed or not group then return end
        P.OpenRuleColors(self, group.title, mod.id, {}, nil, function() return ColorTargets(mod, group.dotColors, Scope(mod)) end)
    end)
    local reset = P.EditorSettingRows.ResetButton(header, function()
        local group = header.colorGroup
        if group and not P.Combat() then mod.rows.Reset(mod.rows.ResetKeys(group.dotColors)) end
    end)
    reset:ClearAllPoints()
    reset:SetPoint("RIGHT", dots, "LEFT", -2, 0)
    M.AddTooltip(reset, Tr("Reset colors"), Tr("Reset only the changed colors in this section."))
    header.colorDots, header.colorReset = dots, reset
    return dots
end

-- Both placements share the same picker, disabled reason and color-only reset.
local function UpdateDots(mod, header, section)
    local dots, colors = header.colorDots, section and section.dotColors
    header.colorGroup = colors and section
    local changed = colors and mod.rows.RowChanges(colors) or false
    header.colorReset:SetShown(changed)
    if colors then
        local usable, why = Usable(mod, colors, Scope(mod))
        dots.greyed, dots.reason = not usable or nil, why
        dots:SetAlpha(usable and 0.88 or 0.38)
    end
    return changed
end

-- The heading's ::: , left of its switch or value.
function HomesList.PaintColors(mod, group)
    local header, colors = group.header, group.registry.dotColors
    local dots = header.colorDots or colors and NewDots(mod, header)
    if not dots then return end
    dots:SetShown(colors ~= nil)
    local changed = UpdateDots(mod, header, group.registry)
    local switch = header.homeSwitch
    dots:ClearAllPoints()
    dots:SetPoint("RIGHT", switch and switch:IsShown() and switch or header.count, "LEFT", -4, 0)
    header.title:SetPoint("RIGHT", changed and header.colorReset or colors and dots or header.count, "LEFT", -6, 0)
end

-- Return the extra width for the reset next to the inspector's existing color chip, or nil for no palette.
function HomesList.InspectorColors(mod, inspector, part, scope)
    local home = mod.homes.Shown(inspector.ui, part)
    local section = home and home.def.headerColors and mod.homes.Sections(home.panel, scope, mod.rows.SuiteFont(), part).headerColors
    if not section and not inspector.colorGroup then return end
    if not inspector.headerPalette then
        local dots = NewDots(mod, inspector, inspector.chips.colors)
        inspector.headerPalette = { header = inspector, frame = dots }
    end
    inspector.headerPalette.registry = section
    local changed = UpdateDots(mod, inspector, section)
    if section then return changed and inspector.colorReset:GetWidth() + 2 or 0 end
end

-- A jump to a color behind a section's ::: (a search hit, a link): its dots pulse. True when the section holds `key`.
function HomesList.FlashColor(group, key, quiet)
    local colors = group.registry.dotColors
    for _, candidate in ipairs(colors and colors.keys or {}) do
        if candidate == key then
            if not quiet then P.EditorChips.FlashWidget(group.header.colorDots, "warning") end
            return true
        end
    end
    return false
end

-- A jump to a part's switch that its section's heading carries (it has no row, EditorHomes Group): it pulses.
function HomesList.FlashSwitch(group, key, quiet)
    local switch = group.header.homeSwitch
    if key ~= group.registry.switchKey or not (switch and switch:IsShown()) then return false end
    if not quiet then P.EditorChips.FlashWidget(switch, "warning") end
    return true
end

function HomesList.Bind(mod, homes)
    homes.ListModel = function(base) return HomesList.Model(mod, base) end
end
