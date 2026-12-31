local _, P = ...
local Suite, M, S = P.Suite, P.M, P.S
-- Suite pages join MSUF's navigation groups by id, in this order. Each page
-- names its group and its place there (nav, navOrder of P.RegisterPage). A
-- host menu without a group (Retail MSUF still has Appearance and Features)
-- uses the fallback group, or gets the group title in front of its last group.
local NAV_GROUPS = {
    { id = "combat", title = "Combat" },
    { id = "interface", title = "Interface" },
    { id = "style", title = "Style", fallback = "appearance" },
    { id = "general", title = "General", fallback = "features", after = "gameplay" },
}
if Suite.ProfileWorkbenchBridge.HistoryOwned() then
    P.historyRegistered = true
elseif type(M.RegisterHistoryProvider) == "function" then
    P.historyRegistered = M.RegisterHistoryProvider("MSUF_Suite", P.CaptureHistoryState, P.RestoreHistoryState) == true
end

-- Both single-line regions already end at the session count. Restore the full
-- undo label only when the host shortened it before measuring the footer.
if M.ShowHistoryFeedback and M.RefreshHistoryControls and M.GetHistoryState and M.ShortenUtf8 and M.Format then
    local function Expand(feedback)
        local row = M.historyControls
        if not row or not row:IsVisible() or P.Combat() then return end
        local field = feedback and row.feedback or row.label
        local text = field and field:GetText()
        if not text or text:sub(-3) ~= "..." then return end
        local state = M.GetHistoryState()
        if state.undoChange then return end -- the host measures the full change itself
        local label = state.undoLabel
        if not label then return end
        if feedback then
            if M.ShortenUtf8(label, 30) == text then P.SetTranslatedText(field, label) end
        elseif M.Format("Last change: %s", M.ShortenUtf8(label, 60)) == text then
            P.SetTranslatedText(field, M.Format("Last change: %s", label))
        end
    end
    hooksecurefunc(M, "ShowHistoryFeedback", function() Expand(true) end)
    hooksecurefunc(M, "RefreshHistoryControls", function() Expand(false) end)
end

-- The HD host atlas gives each Suite destination its own recognizable symbol.
-- Older hosts retain their existing atlas cells (HostBridgeMenu AddNavIcon).
local HD_NAV_ICONS = {
    suite_nameplates = { 0, 3 }, suite_cooldownManager = { 1, 3 },
    suite_buffReminders = { 2, 3 }, suite_hud = { 3, 3 },
    suite_actionbars = { 4, 3 }, suite_minimap = { 5, 3 },
    suite_damageMeter = { 6, 3 }, suite_bags = { 7, 3 },
    suite_chat = { 0, 4 }, suite_dataTexts = { 1, 4 },
    suite_skin = { 2, 4 }, suite_tooltips = { 4, 0 }, suite_qualityOfLife = { 3, 4 },
    -- Shapes: the stacked layers until the atlas has a shapes symbol.
    suite_shapes = { 5, 1 },
}
-- Atlas version 3 (MSUF 8.0) has own symbols where these pages shared Chat's, Gameplay's and Miscellaneous'.
local HD_NAV_ICONS_V3 = { suite_tooltips = { 7, 2 }, suite_devMode = { 0, 5 } }
local function AddIcons()
    local v3 = (tonumber(P.T.navIconAtlasVersion) or 0) >= 3
    for _, page in ipairs(P.pages) do
        local hdIcon = v3 and HD_NAV_ICONS_V3[page.key] or HD_NAV_ICONS[page.key]
        P.HM.AddNavIcon(page.key, { icon = page.icon, hdIcon = hdIcon, accent = page.accent })
    end
end

-- Keep unavailable destinations visible and clickable so they can explain how
-- to turn the AddOn on. A saved module switch and Blizzard's AddOn switch are
-- separate: dormant load-on-demand modules still need their settings page.
local ADDON_NOTICE = "Turned off in the game's AddOns list."
-- Every catalog module per page; the page reset and the AddOn checks use it.
P.QoLOwners.Register()
local PAGE_MODULES = {}
for _, id in ipairs(Suite.SuiteOrder) do
    local key = P.QoLOwners.PageFor(id) or P.catalog[id].page
    if key then
        local modules = PAGE_MODULES[key] or {}
        PAGE_MODULES[key] = modules
        modules[#modules + 1] = id
    end
end
local function PageAddOnEnabled(key)
    -- Skinning also shows Suite modules (QualityOfLifeOwners.lua: the
    -- Battle.net toast; they stay on Quality of Life when the skin AddOn
    -- is off at load). A skin AddOn turned off later leaves the page to them.
    if key == "suite_tooltips" then return Suite.Client.AddOnEnabled("MSUF_Suite_Tooltips") == true end
    if key == "suite_skin" and Suite.Client.AddOnEnabled("MSUF_Suite_Skin") then return true end
    local modules = PAGE_MODULES[key]
    if not modules then return key ~= "suite_skin" end
    for _, id in ipairs(modules) do
        if Suite.Client.AddOnEnabled(P.catalog[id].addon) then return true end
    end
    return false
end
local function PageEnabled(key)
    if not PageAddOnEnabled(key) then return false, P.Tr(ADDON_NOTICE) end
    if key == "suite_devMode" then
        local dev = Suite.DevMode
        if M.activeKey == key or dev and (dev.IsShownInMenu() or dev.HasActiveState()) then return true end
        return false, P.Tr("Hidden"), true
    end
    if key == "suite_skin" and P.SkinningEnabled() then return true end
    local modules = PAGE_MODULES[key]
    if not modules and key ~= "suite_skin" then return true end
    local needsRuntime = key == "suite_cooldownManager" or key == "suite_buffReminders"
    for _, id in ipairs(modules or {}) do
        local spec = P.catalog[id]
        -- Settings-only pages such as Shapes have no runtime switch.
        if (spec.settingsOnly or S.Config(id).enabled) and Suite.Client.AddOnEnabled(spec.addon)
            and (not needsRuntime or Suite.Client.IsAddOnLoaded(spec.addon)) then
            return true
        end
    end
    return false, P.Tr("Off")
end
local function NavRow(page, group)
    return {
        key = page.key, label = page.label, group = group,
        availability = function() return PageEnabled(page.key) end,
    }
end

local function FindTitle(items, id)
    for i, item in ipairs(items) do
        if item.title and item.id == id then return i end
    end
end

-- Resolves the group a spec's pages join, creating its title when the host
-- has neither the group nor its fallback.
local function ResolveGroup(items, spec)
    if FindTitle(items, spec.id) then return spec.id end
    if spec.fallback and FindTitle(items, spec.fallback) then return spec.fallback end
    local at = #items + 1
    for i = #items, 1, -1 do
        if items[i].title then
            at = i
            break
        end
    end
    table.insert(items, at, { title = spec.title, id = spec.id })
    return spec.id
end

-- Row index a new page of `group` goes after: the `after` page when the group
-- holds it, else the group's last row (its title while it is empty).
local function InsertIndex(items, group, after)
    local last = FindTitle(items, group)
    for i = last + 1, #items do
        local item = items[i]
        if item.title or item.header then break end
        if item.group == group then
            last = i
            if after and item.key == after then break end
        end
    end
    return last
end

-- The page keys of one navigation group, in their declared order.
local function NavigationGroups()
    local groups = {}
    for _, page in ipairs(P.pages) do
        local group = groups[page.nav]
        if not group then
            group = {}
            groups[page.nav] = group
        end
        local pos = #group + 1
        while pos > 1 and group[pos - 1].navOrder > page.navOrder do
            group[pos] = group[pos - 1]
            pos = pos - 1
        end
        group[pos] = page
    end
    for _, group in pairs(groups) do
        for i, page in ipairs(group) do group[i] = page.key end
    end
    return groups
end

-- Navigation rows are inserted in place (other Menu2 files hold references
-- to these tables).
local function AddNavigation()
    local groups = NavigationGroups()
    local items = M.navItems
    if type(items) ~= "table" then return false end
    local pagesByKey = {}
    for _, page in ipairs(P.pages) do pagesByKey[page.key] = page end
    for _, item in ipairs(items) do
        if item.key and pagesByKey[item.key] then return true end
    end
    local placed = {}
    local function Place(spec, keys)
        local group = ResolveGroup(items, spec)
        local after = spec.after
        for _, key in ipairs(keys) do
            local page = pagesByKey[key]
            if page and not placed[key] then
                table.insert(items, InsertIndex(items, group, after) + 1, NavRow(page, group))
                placed[key], after = true, key
            end
        end
    end
    for _, spec in ipairs(NAV_GROUPS) do Place(spec, groups[spec.id] or {}) end
    -- A page without a known group still gets a row, at the end of Interface.
    for _, page in ipairs(P.pages) do
        if not placed[page.key] then Place(NAV_GROUPS[2], { page.key }) end
    end
    if type(M.navPrimaryForKey) == "table" then
        for _, page in ipairs(P.pages) do M.navPrimaryForKey[page.key] = page.key end
    end
    if type(M.ALIASES) == "table" then
        for _, alias in ipairs(P.GameplayPage.registered and P.GameplayPage.aliases or {}) do
            if M.ALIASES[alias] == nil then M.ALIASES[alias] = "gameplay" end
        end
        for _, page in ipairs(P.pages) do
            if M.ALIASES[page.key] == nil then M.ALIASES[page.key] = page.key end
            for _, alias in ipairs(page.aliases or {}) do
                if M.ALIASES[alias] == nil then M.ALIASES[alias] = page.key end
            end
        end
    end
    return true
end

-- Off in the game's AddOn list: the page names the module and where to turn it on; once the player did, "Reload"
-- (it asks first) starts it. No button opens the list: from this insecure page that would taint Blizzard's panels.
local function AddOnNotice(ctx, page)
    local name = P.Tr(page.label)
    local notice = P.Text(ctx.wrapper, "", 16, -20, math.max(240, (ctx.width or 720) - 32))
    P.SetTranslatedText(notice, P.Tr("%s is turned off in the game's AddOns list."):format(name) .. "\n"
        .. P.Tr("Turn it on there: game menu \226\128\186 AddOns."))
    local top = -20 - math.ceil(notice:GetStringHeight() or 24) - P.T.spacing.md
    local reload = P.Button(ctx, ctx.wrapper, "Reload", 16, top, 120, function()
        P.Confirm("addon-reload", P.Tr("%s starts after a reload. Reload now?"):format(name),
            function() if not P.Combat() then ReloadUI() end end, P.Tr("Reload"), P.Tr("Not now"))
    end, function() return PageAddOnEnabled(page.key) and not P.Combat() end)
    local function Shown() reload:SetShown(PageAddOnEnabled(page.key)) end
    Shown()
    M.TrackRefresh(ctx, Shown)
    return -top + P.T.controlHeights.button + 28
end

-- Each refresh pass of a Suite page starts with fresh module availability
-- (Bridge.lua): the first refresher a page registers clears it.
local function PageBuilder(page)
    return function(ctx, ...)
        if not P.LoadEditors() then return end
        M.TrackRefresh(ctx, P.ForgetAvailability)
        if not PageAddOnEnabled(page.key) then
            local height = AddOnNotice(ctx, page)
            -- A page may keep actions below it that need no module of its
            -- own (Skinning: Pages/Appearance.lua).
            if page.notice then height = 12 - page.notice(ctx, 20 - height) end
            ctx:SetContentHeight(height)
            return
        end
        -- A module page its switch turned off shows only the switch (Menu/ModuleSwitch.lua).
        local switch = P.ModuleSwitch
        switch.Built(page.key)
        if switch.Has(page.key) and not switch.On(page.key) then return switch.OffCard(ctx, page.key) end
        return page.build(ctx, ...)
    end
end

local EDITOR_PAGES = {
    suite_actionbars = true, suite_bags = true, suite_chat = true, suite_damageMeter = true, suite_dataTexts = true,
    suite_hud = true, suite_minimap = true, suite_nameplates = true, suite_skin = true, suite_tooltips = true,
}

-- The preview target is in physical screen pixels. The surrounding controls use the menu's own units.
function P.EditorPreviewUnits(frame)
    if not (frame and frame.GetEffectiveScale and GetPhysicalScreenSize and UIParent) then return 420 end
    local physical = GetPhysicalScreenSize()
    local logical = UIParent:GetWidth()
    local scale = frame:GetEffectiveScale()
    if type(physical) ~= "number" or type(logical) ~= "number" or type(scale) ~= "number"
        or physical <= 0 or logical <= 0 or scale <= 0 then return 420 end
    local units = math.ceil(420 * logical * UIParent:GetEffectiveScale() / (physical * scale))
    return math.max(frame.minPreviewUnits or 0, units)
end

local function PreferredEditorWidth(frame)
    -- Minimum rails (160 and 320), two 12-unit gaps, and the host wrapper/section/Nameplates insets.
    return P.EditorPreviewUnits(frame) + 160 + 320 + 24 + 80
end

-- The host caches the editor and its off card independently, including each view's search registrations.
local function ModuleView(key)
    local switch = rawget(P, "ModuleSwitch")
    if switch and switch.Has(key) and not switch.On(key) then return "off" end
    return "on"
end

local function RegisterPages()
    for _, page in ipairs(P.pages) do
        local key = page.key
        local switched = EDITOR_PAGES[key] and key ~= "suite_skin" or key == "suite_cooldownManager" or key == "suite_buffReminders"
        M.RegisterPage(key, { title = page.title, build = PageBuilder(page), version = 1,
            variantKey = switched and ModuleView or nil,
            preferredContentWidth = EDITOR_PAGES[page.key] and PreferredEditorWidth or nil })
    end
end

-- Menu2 owns the toolbar and confirmation UI. Suite pages take part in its
-- page reset through the Suite's host bridge (MSUF_Suite/Core/HostBridge.lua):
-- a provider on Menu2 hosts with host API v1, the wrapped reset functions on
-- older hosts. These handlers are the Suite's half of either.
local function PageResetSpecs()
    local pages, specs = {}, {}
    for _, page in ipairs(P.pages) do
        pages[page.key], specs[page.key] = true, page
        if page.resetTargets then
            for _, target in ipairs(page.resetTargets) do
                pages[target.key], specs[target.key] = true, target
            end
        end
    end
    return pages, specs
end

local function PageResetHandlers()
    local pages, specs = PageResetSpecs()
    local function ResolveKey(key)
        local page = specs[key]
        return page and page.resolveResetKey and page.resolveResetKey() or key
    end
    -- The page's title in the reader's language (its key when it has none).
    local function PageTitle(key)
        local page = specs[ResolveKey(key)]
        return page and P.Tr(page.title) or key
    end
    local handlers = { pages = pages, withHistory = P.WithHistory, confirm = P.Confirm, combat = P.Combat }
    handlers.resolveConfirmKey = ResolveKey
    function handlers.canReset(key)
        local page = specs[ResolveKey(key)]
        return page ~= nil and page.reset ~= false and PageAddOnEnabled(page.ownerPage or key)
            and (not page.canReset or page.canReset())
    end
    function handlers.warning(key)
        -- Older providers may confirm the parent key and resolve its tab on Yes.
        if specs[key].resolveResetKey then return M.Tr("Reset page") end
        return string.format(P.Tr("Reset %s to defaults?\n\nThis resets all settings on this Suite page for the active profile."),
            PageTitle(key))
    end
    function handlers.label(key)
        return string.format(P.Tr("Reset %s"), PageTitle(key))
    end
    -- Skinning resets the skin, while its AddOn is on, and then the Suite
    -- modules it shows.
    local function SkinAddOn(key)
        return key == "suite_skin" and Suite.Client.AddOnEnabled("MSUF_Suite_Skin")
    end
    function handlers.prepare(key)
        local page = specs[ResolveKey(key)]
        if not page then return false end
        if page.prepareReset then return page.prepareReset() end
        return not SkinAddOn(key) or Suite.Skin.EnsureEngine() == true
    end
    function handlers.run(key)
        if SkinAddOn(key) and not P.ResetSkinPage() then return false end
        local page = specs[ResolveKey(key)]
        if not page then return false end
        if page.resetPage then return page.resetPage() == true end
        local modules = PAGE_MODULES[key]
        if not modules then return key == "suite_skin" end
        for _, id in ipairs(modules) do
            local moved = key == "suite_qualityOfLife" and
                (P.PlayerAurasPage.Relocated(id) or P.GameplayPage.Relocated(id))
            -- The messenger applies its own shape and recording status later in this page reset.
            local alsoReset = key == "suite_chat" and id == "chat" and "chatMessenger"
            if not moved and not S.Reset(id, alsoReset) then return false end
        end
        return true
    end
    function handlers.finish()
        P.Refresh()
        if M.ShowStatusFeedback then M.ShowStatusFeedback(P.Tr("Page reset"), "ok", 1.5) end
    end
    return handlers
end

local function InstallPageResets()
    P.pageResetMode = Suite.HostBridge.RegisterPageResets(M, PageResetHandlers())
end

AddIcons()
P.GameplayPage.Register()
local nameplateTextures = P.NameplateBarTextures
if nameplateTextures then nameplateTextures.Register() end
local nameplateFonts = P.NameplatesHostOptions
if nameplateFonts then nameplateFonts.Register() end
RegisterPages()

Suite.HostBridge.WatchMenuContent(M, function(frame, token)
    local client = Suite.Skin.Acquire("menuContent")
    -- Menu2 supplies the completed page container. Its explicit paint signal
    -- needs one fade, not a native-menu discovery walk or a second OnShow fade.
    if client and client.AnimateContent then client:AnimateContent(frame, token) end
end, function(frame)
    return Suite.Skin.RegisterMenu(frame, "menuContent", true)
end)

-- Menu2 asks for rows only while its layer overview is open. Menu/LayerProvider.lua lists every layered
-- Suite part (Suite settings stay in the Suite profile, written through its validated, history-aware setter).
local SURFACE_AREAS = { suite_hud = "Suite HUD", suite_qualityOfLife = "Suite Quality of Life" }
local function SurfaceArea(id)
    local page = P.QoLOwners.PageFor(id) or P.catalog[id].page
    return P.PreviewLayerMenu.AREA[id] or SURFACE_AREAS[page] or "Suite"
end
local function SurfaceRow(sink, spec, config, row)
    local id, key = spec.id, row.key
    local menu = P.PreviewLayerMenu
    sink:Layer(menu.Descriptor({
        module = id, area = SurfaceArea(id), scope = spec.title, label = row.label or "MSUF layer",
        enabled = config.enabled, info = menu.Number(key, config[key] or -1),
        write = function(value) return P.SetMany(id, { [key] = value }) end,
    }))
end

P.SurfaceLayers = {}
function P.SurfaceLayers.Rows(sink)
    -- The live Battle.net toast belongs to Blizzard. Its existing raise
    -- switch is the only supported placement, including in the preview.
    local toast = S.Config("bnetToast")
    sink:Layer(P.PreviewLayerMenu.Descriptor({
        module = "bnetToast", area = SurfaceArea("bnetToast"), scope = P.catalog.bnetToast.title,
        label = "Show the toast above other frames", enabled = toast.enabled,
        info = { key = "raise", value = toast.raise, base = 0, toggle = true, on = 1 },
        write = function(value) return P.SetMany("bnetToast", { raise = value }) end,
    }))
    for _, id in ipairs(Suite.SuiteOrder) do
        local spec = P.catalog[id]
        if spec.hudLayers then
            local config = S.Config(id)
            for _, row in ipairs(spec.hudLayers) do SurfaceRow(sink, spec, config, row) end
        end
    end
end

local function RegisterSuiteLayers()
    if type(M.RegisterLayerOverviewProvider) ~= "function" then return end
    M.RegisterLayerOverviewProvider("suite-owned-surfaces", P.LayerProvider.Rows)
end

-- MSUF's Icon Skins page (Style > Icon Skins) is the one place where skins
-- are chosen: "Where It Applies" gets a row per built-in cooldown manager bar,
-- one for the custom bars and one for all action bars, each the hidden
-- iconSkin rule of its bars written with history like every Suite setting.
-- The page reads the area's icon shape and sets it when a skin for another
-- shape is picked (the shape itself is chosen on the module page; the
-- minimap's never moves, FixedShapeArea). A few rows
-- add a sample to the page's "Your Icons" strip. The module pages show the
-- area's skin through P.IconSkinKey and HostBridge.IconSkinStatusRow.
local SKIN_SAMPLES = { ess = "Interface\\Icons\\Spell_Nature_Lightning", buf = "Interface\\Icons\\Spell_Holy_WordFortitude" }
local CUSTOM_SLOT = {}
for _, slot in ipairs(Suite.CDM.SLOTS) do CUSTOM_SLOT[slot.key] = slot.custom == true end
function P.IconSkinKey(slot)
    if slot == "actionbars" then return "suite_actionbars" end
    if slot == "minimap" then return "suite_minimap" end
    if slot == "buffReminders" then return "suite_buffreminders" end
    if slot == "damageMeter" then return "suite_damageMeter" end
    return "suite_cdm_" .. (CUSTOM_SLOT[slot] and "custom" or slot)
end
local function IndexOf(list, value)
    for i = 1, #list do
        if list[i] == value then return i end
    end
end
-- The shape of an area's bars. Custom bars with different shapes answer
-- MIXED, which fits no skin: a skin picked for them sets every bar's shape.
local function SharedShape(id, keys, ids)
    local value = P.Get(id, keys[1])
    for i = 2, #keys do
        if P.Get(id, keys[i]) ~= value then return "MIXED" end
    end
    return ids[value] or "RECTANGLE"
end
-- Writes one value to every key in `keys` (custom bars share a row).
local function WriteAll(id, keys, value)
    if #keys == 1 then return P.Set(id, keys[1], value) end
    local values = {}
    for i = 1, #keys do values[keys[i]] = value end
    return P.SetMany(id, values)
end
-- Keep the user's explicit or inherited shaped slot when the host can
-- paint this particular skin on it. Other shapes still use MatchShape.
function P.KeepCDMShape(shapeKey, value)
    local choice = P.Get("cooldownManager", shapeKey)
    local shape = choice == 1 and Suite.ShapeArt.Follow("cooldownManager") or Suite.IconShapeIds[choice]
    return Suite.HostBridge.FitsIconSkin(shape) and Suite.HostBridge.IconSkinLook(value, shape) ~= nil
end

-- A skin made for another shape is written with that shape in one step, as
-- the page's MatchShape would set it right after: the page then finds the
-- shape matching, and the module restyles once. No skin (also a Like default
-- whose default is none, as after the page's reset) leaves the shape alone.
local function WriteSkin(id, skinKeys, shapeKeys, ids, value, borderKeys)
    local wanted = Suite.HostBridge.IconSkinShape(value)
    local index = wanted and wanted ~= SharedShape(id, shapeKeys, ids) and IndexOf(ids, wanted)
    if not index and not borderKeys then return WriteAll(id, skinKeys, value) end
    local values = {}
    for i = 1, #skinKeys do values[skinKeys[i]] = value end
    if index then
        for _, key in ipairs(shapeKeys) do
            if id ~= "cooldownManager" or not P.KeepCDMShape(key, value) then values[key] = index end
        end
    end
    if borderKeys then for i = 1, #borderKeys do values[borderKeys[i]] = true end end
    return P.SetMany(id, values)
end

local function NeedsSkinBorder(id, borderKeys, value)
    if not borderKeys or not Suite.HostBridge.IconSkinShape(value) then return false end
    for i = 1, #borderKeys do
        if not P.Get(id, borderKeys[i]) then return true end
    end
    return false
end
-- The page sets an area's shape when a new default skin wants another one
-- (Page.SelectDefault: after writing the default, before applying it).
-- Written then, the module would restyle with the new shape and the old
-- committed skin, so the area is only marked, and the mark is settled within
-- that page action: by MSUF's report of the committed default (this hook runs
-- before the modules refresh: one write per module, which that refresh then
-- skips, `refreshed`), or by the area's refresh right after the apply when no
-- report comes. Nothing outlives the page action, so an undo, a profile
-- switch or a look edit never moves a shape. The Suite refuses writes in
-- combat: a default picked in a fight leaves the shapes alone (no mark).
local marked, areaWrites, batches = {}, {}, {} -- area key -> true; area key -> its record
local function FlushShapes(refreshed)
    if not next(marked) then return end
    if not Suite.InCombat() then
        -- Each bar on its own (the custom bars share a row but can differ
        -- after a bar reset): only a bar that follows the default (DEFAULT,
        -- the catalog rules' default) takes its shape; a bar with its own
        -- skin keeps its shape.
        for key in pairs(marked) do
            local a = areaWrites[key]
            for i = 1, #a.shapeKeys do
                local skinKey, shapeKey = a.skinKeys[i] or a.skinKeys[1], a.shapeKeys[i]
                local hasBorder = not a.borderKeys or P.Get(a.id, a.borderKeys[i])
                local wanted = hasBorder and P.Get(a.id, skinKey) == "DEFAULT" and Suite.HostBridge.IconSkinShape("DEFAULT")
                local index = wanted and IndexOf(a.ids, wanted)
                if index and wanted ~= a.ids[P.Get(a.id, shapeKey)]
                    and (a.id ~= "cooldownManager" or not P.KeepCDMShape(shapeKey, "DEFAULT")) then
                    local values = batches[a.id] or {}
                    batches[a.id] = values
                    values[shapeKey] = index
                end
            end
        end
        for id, values in pairs(batches) do
            batches[id] = nil
            if P.SetMany(id, values) and refreshed then refreshed[id] = true end
        end
    end
    for key in pairs(marked) do marked[key] = nil end
end
local function SkinArea(key, group, label, order, id, skinKeys, shapeKeys, ids, icon, borderKeys)
    areaWrites[key] = { id = id, skinKeys = skinKeys, shapeKeys = shapeKeys, ids = ids, borderKeys = borderKeys }
    local deferred
    return {
        key = key, group = P.Tr(group), label = P.Tr(label), order = order, icon = icon, module = id,
        -- The custom bars' row reads Like default while any of them follows the
        -- default (a bar reset), so a new default reaches it: Page.SelectDefault
        -- matches only rows that read DEFAULT, and FlushShapes then moves only
        -- the bars that follow it.
        read = function()
            for i = 2, #skinKeys do
                if P.Get(id, skinKeys[i]) == "DEFAULT" then return "DEFAULT" end
            end
            return P.Get(id, skinKeys[1])
        end,
        asks = function(value) return NeedsSkinBorder(id, borderKeys, value) end,
        write = function(value)
            if NeedsSkinBorder(id, borderKeys, value) then
                -- The host also tries to match the shape during this gesture.
                -- A pending confirmation owns both changes until accepted.
                deferred = true
                if not P.LoadEditors() then return false end
                return P.CDMPage.ConfirmIconBorder(key, true, function()
                    WriteSkin(id, skinKeys, shapeKeys, ids, value, borderKeys)
                end)
            end
            return WriteSkin(id, skinKeys, shapeKeys, ids, value)
        end,
        shape = function() return SharedShape(id, shapeKeys, ids) end,
        setShape = function(shape)
            if deferred or not IndexOf(ids, shape) or Suite.InCombat() then return false end
            marked[key] = true
            return true
        end,
        refresh = function()
            deferred = nil
            FlushShapes()
        end,
    }
end
-- An area drawn square only (no shape setting): the page offers it only the
-- square skins.
local function SquareArea(key, group, label, order, id, skinKey, icon)
    return {
        key = key, group = P.Tr(group), label = P.Tr(label), order = order, icon = icon, module = id,
        read = function() return P.Get(id, skinKey) end,
        write = function(value) return P.Set(id, skinKey, value) end,
    }
end

local function PlayerAuraArea(key, label, order, skinKey)
    local area = SquareArea(key, "Player aura layout", label, order, "playerAuras", skinKey)
    area.read = function()
        local _, displayed = Suite.HostBridge.PlayerAuraSkin(P.Get("playerAuras", skinKey))
        return displayed
    end
    return area
end
-- An area whose shape belongs to its module page alone: the minimap's shape
-- sets its mask, terrain and ring and is part of its style preset (Ember is
-- round), so a skin never writes it. The map can use alternate skin art
-- drawn for its current shape.
local function FixedShapeArea(key, group, label, order, id, skinKey, shapeKey, ids, icon)
    local area = SquareArea(key, group, label, order, id, skinKey, icon)
    area.shape = function() return ids[P.Get(id, shapeKey)] or "RECTANGLE" end
    area.skinVariants = true
    return area
end
-- Whether a row's icons are drawn now (Page.RegisterArea `available`): while
-- one of `ids` runs (the controller's state). Otherwise the page dims the row
-- and shows why: the module's own status when it is enabled but does not run
-- (its addon off in the AddOns list, failed, not on this client), else
-- `reason`, which names the module to turn on.
local function Running(ids, reason)
    return function()
        for i = 1, #ids do
            local state = S.states[ids[i]]
            if state and state.active and not state.error then return true end
        end
        if P.Get(ids[1], "enabled") == true then return false, P.StatusText(ids[1]) end
        return false, P.Tr(reason)
    end
end
local function RegisterIconSkinAreas()
    if not Suite.HostBridge.HasIconSkinAreas(M) then return end
    local CDM, specs, customSkins, customShapes, customBorders = Suite.CDM, {}, {}, {}, {}
    for i, slot in ipairs(CDM.SLOTS) do
        local keys = CDM.KEYS[slot.key]
        if slot.custom then
            customSkins[#customSkins + 1], customShapes[#customShapes + 1] = keys.iconSkin, keys.iconShape
            customBorders[#customBorders + 1] = keys.showIconBorder
        else
            specs[#specs + 1] = SkinArea(P.IconSkinKey(slot.key), "Cooldown Manager", slot.title, i, "cooldownManager",
                { keys.iconSkin }, { keys.iconShape }, Suite.IconShapeIds, SKIN_SAMPLES[slot.key], { keys.showIconBorder })
        end
    end
    specs[#specs + 1] = SkinArea(P.IconSkinKey("c1"), "Cooldown Manager", "Custom bars", #CDM.SLOTS, "cooldownManager",
        customSkins, customShapes, Suite.IconShapeIds, nil, customBorders)
    specs[#specs + 1] = SkinArea(P.IconSkinKey("actionbars"), "Action Bars", "All action bars", 1, "actionbars",
        { "iconSkin" }, { "buttonShape" }, Suite.ActionBarEnum.BUTTON_SHAPE_IDS, "Interface\\Icons\\Ability_Warrior_Charge")
    -- Blizzard's own player buffs and debuffs beside the minimap, as the
    -- Player aura layout module draws them.
    specs[#specs + 1] = PlayerAuraArea("suite_playerauras_buffs", "Buffs", 1, "buffSkin")
    specs[#specs + 1] = PlayerAuraArea("suite_playerauras_debuffs", "Debuffs", 2, "debuffSkin")
    specs[#specs + 1] = FixedShapeArea(P.IconSkinKey("minimap"), "Minimap", "Map", 1, "minimap",
        "iconSkin", "shape", { "RECTANGLE", "CIRCLE", "RECTANGLE" }, "Interface\\Icons\\INV_Misc_Map_01")
    specs[#specs + 1] = SkinArea(P.IconSkinKey("buffReminders"), "Buff Reminders", "Icons", 1, "buffReminders",
        { "iconSkin" }, { "iconShape" }, Suite.IconShapeIds, SKIN_SAMPLES.buf)
    specs[#specs + 1] = SquareArea(P.IconSkinKey("damageMeter"), "Damage Meter", "Bar icons", 1, "damageMeter", "iconSkin")
    local running = {
        minimap = Running({ "minimap" }, "Turn on the Minimap to skin this map."),
        buffReminders = Running({ "buffReminders" }, "Turn on Buff Reminders to skin these icons."),
        damageMeter = Running({ "damageMeter" }, "Turn on the Damage Meter to skin these icons."),
        cooldownManager = Running({ "cooldownManager" }, "Turn on the Cooldown Manager to skin these icons."),
        actionbars = Running({ "actionbars" }, "Turn on Action Bars to skin these buttons."),
        playerAuras = Running({ "playerAuraSkins", "playerAuras" },
            "Turn on Player aura skins (Quality of Life) to skin these icons."),
    }
    for _, spec in ipairs(specs) do spec.available = running[spec.module] end
    Suite.HostBridge.RegisterIconSkinAreas(M, specs)
end

RegisterSuiteLayers()
RegisterIconSkinAreas()
InstallPageResets()
local added = AddNavigation()
-- Menu2 builds its navigation once per session. If the window already exists
-- (options were opened before the suite attached), the rows appear after a reload.
if added and M.frame then
    Suite.Print(P.Tr("Reload the interface to show the Suite pages in the MSUF menu."))
end

-- The menu can attach before the controller starts. Undo or a profile switch can restore the loaded tracker.
local trackerAtAttach = P.Get("objectives", "enabled") == true
local TRACKER_RELOAD = "quest-tracker-reload"
local reloadProfile, reloadName, reloadKey
local function Applied(name, hudQuestion)
    local loaded = S.trackerAtLogin
    if loaded == nil then loaded = trackerAtAttach end
    local needed = (P.Get("objectives", "enabled") == true) ~= loaded
    local profile = needed and Suite.DB or nil
    name = needed and (name or Suite.Database.GetActiveProfileName()) or nil
    if profile == reloadProfile and name == reloadName then
        if not needed then return end
        if not hudQuestion then P.RebindQuestion(reloadKey)
        elseif P.HideQuestion(TRACKER_RELOAD) then reloadKey = hudQuestion end
        return
    end
    reloadProfile, reloadName = profile, name
    reloadKey = needed and hudQuestion or TRACKER_RELOAD
    if not needed or hudQuestion then
        P.HideQuestion(TRACKER_RELOAD)
    else
        P.Confirm(TRACKER_RELOAD, P.Tr("The new quest tracker takes over after a reload. Reload now?"),
            function() if not P.Combat() then ReloadUI() end end, P.Tr("Reload"), P.Tr("Not now"), true)
    end
end
-- The switch refreshes once after the whole HUD change, when the final tracker state is known.
local changingHUD
function P.WithHUDReload(change, page, hudQuestion)
    changingHUD = true
    local done = Suite.Dispatch(change, page)
    changingHUD = nil
    Applied(nil, done and hudQuestion)
    return done
end
function P.WithdrawHUDReload(key, pending)
    if reloadKey ~= key then return end
    reloadKey = TRACKER_RELOAD
    if not pending then return end
    reloadProfile, reloadName = nil, nil
    Applied()
end
-- Edit Mode can restore a HUD member while the menu's shape listener is asleep.
local closedAt
local function ProfileApplied(name)
    if closedAt and reloadKey and reloadKey ~= TRACKER_RELOAD then
        P.ModuleSwitch.WithdrawRestoredHUD()
    end
    Applied(name)
end
-- RefreshAll, the pages' profile listeners (P.listeners) and the shape hook live while the window is open
-- (MenuRuntime Resume to its quiesce), so a closed menu runs no Suite code. The next open repaints after a
-- closed write (Suite.Options.stale) and replays a missed profile switch. A host without that runtime keeps them.
local function RefreshAll()
    if changingHUD then return end
    Applied()
    P.Refresh()
end
local function NotifyPages(_, domain, reason)
    -- Workbench-owned Undo and Redo restore the profile without calling the options history provider.
    if domain == "profile" and not P.Combat() then P.Refresh() end
    for owner, callback in pairs(P.listeners) do Suite.Dispatch(callback, owner, domain, reason) end
end
local function Session(open)
    local options = Suite.Options
    options.RefreshAll = open and RefreshAll or nil
    Suite.HostBridge.OnIconSkinsChanged("MSUF_Suite_Options.shapes", open and FlushShapes or nil)
    if not open then
        Suite.Registry.RemoveListener(P.listeners)
        closedAt = closedAt or Suite.Registry.profiles
        return
    end
    Suite.Registry.AddListener(P.listeners, NotifyPages)
    if closedAt and closedAt ~= Suite.Registry.profiles then NotifyPages(nil, "profile") end
    closedAt = nil
    if options.stale then
        options.stale = nil
        RefreshAll()
    end
end
Suite.Options = {
    Applied = ProfileApplied,
    BuildColorsCategory = function(ctx, builder, id)
        if P.LoadEditors() then P.BuildColorsCategory(ctx, builder, id) end
    end,
    ApplyForeverStyle = function() return P.ApplyForeverStyle() end,
}
local runtime = M.MenuRuntime
local sessions = runtime and runtime.Resume and runtime.SetQuiesceSettler
if sessions then
    hooksecurefunc(runtime, "Resume", function()
        Session(true)
        P.EditorSession(true)
    end)
    runtime:SetQuiesceSettler("MSUF_Suite_Options", function()
        P.EditorSession(false)
        Session(false)
    end)
end
Session(not sessions or M.frame ~= nil and M.frame:IsShown())
Suite.Menu.attached = true
-- Seed transition tracking after the initialized Suite has attached its menu.
Applied()
