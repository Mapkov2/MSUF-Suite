local _, P = ...
local NS, S = P.NS, P.Suite
local MM = P.Minimap
local M = MM.M
-- Lifecycle and the split apply. A category re-runs only when one of its
-- settings changed, so a slider touches only what it affects; geometry is the
-- only category that re-renders the map (the zoom nudge).
local HOST_ELEMENT = "external:msuf.blizzard:minimap"
-- A category re-runs when a setting of one of its catalog sections changed
-- (MSUF_Suite/Core/Catalog/Minimap.lua; prefix: every section whose name
-- starts with it) or one of its extra keys: settings another section owns
-- that this category also reads. A new setting of a section joins its
-- categories without another list to maintain.
local CATEGORIES = {
    { name = "geometry", sections = { "hover_size" }, extra = { "size", "shape", "uiShape" } },
    { name = "position", extra = { "point", "x", "y" } },
    { name = "meter", sections = { "meter" } },
    { name = "opacity", extra = { "mapOpacity" } },
    -- The map's show conditions; Refresh applies visibility every time.
    { name = "visibility", sections = { "visibility" } },
    { name = "border", sections = { "shape", "style_presets", "style_art", "style_glow", "style_backdrop" },
        extra = { "size" } },
    { name = "input", sections = { "behavior" }, extra = { "visibility", "hoverResize", "showLanding", "collectButtons",
        "drawerMouseover", "infoCoordinates", "infoCoordinatesMode", "showTracking", "trackingMouseover",
        "infoDifficulty", "infoDifficultyReveal", "dungeonButton", "dungeonShow" } },
    { name = "elements", sections = { "elements", "landing", "dungeon" }, extra = { "infoDifficulty", "borderSize", "stylePreset",
        "infoCalendarDay", "collectButtons" } },
    { name = "drawer", sections = { "addons" }, extra = { "elementRow", "elementSize", "elementSpacing",
        "elementDistance", "borderSize", "borderColor", "borderClassColor", "stylePreset", "showCompartment" } },
    { name = "portals", sections = { "portals" } },
    { name = "specialization", sections = { "specialization" }, extra = { "borderColor", "borderClassColor" } },
    -- Every information text and its tooltip settings.
    { name = "texts", prefix = "info_", extra = { "borderSize", "borderColor", "borderClassColor", "showCalendar", "calendarIcon" } },
}
MM.applyCategories = CATEGORIES
-- A text on mouseover needs the hover catcher (Input.lua NeedsHover).
for _, category in ipairs(CATEGORIES) do
    if category.name == "input" then
        for _, field in ipairs(NS.MinimapInfoFields) do
            if field ~= "Coordinates" then
                category.extra[#category.extra + 1] = "info" .. field
                category.extra[#category.extra + 1] = "info" .. field .. "Reveal"
            end
        end
    end
end

local function Covers(category, section)
    if not section then return false end
    if category.prefix and section:sub(1, #category.prefix) == category.prefix then return true end
    for _, name in ipairs(category.sections or {}) do
        if name == section then return true end
    end
    return false
end

-- category.keys: its extra keys, then its sections' settings in catalog order.
for _, category in ipairs(CATEGORIES) do
    local keys, listed = {}, {}
    for _, key in ipairs(category.extra or {}) do keys[#keys + 1], listed[key] = key, true end
    for _, rule in ipairs(NS.SuiteCatalog.minimap.controls) do
        if not listed[rule.key] and Covers(category, rule.section) then
            keys[#keys + 1], listed[rule.key] = rule.key, true
        end
    end
    category.keys = keys
end

-- The minimap's resolved Shapes values (Core/Shape.lua), read again only after a Shapes change or a full pass.
local function ShapeKey(applied)
    local Shape = NS.Shape
    if applied.__shapeRevision == Shape.Revision() then return applied.__shape end
    return Shape.Family("minimap") .. Shape.Size("minimap") .. Shape.Lean("minimap")
end

local function Dirty(self)
    local c, applied, force, dirty = self.config, self.applied, self.force, self.dirty
    for i = 1, #CATEGORIES do
        local category = CATEGORIES[i]
        local changed = force[category.name] == true
        local keys = category.keys
        for j = 1, #keys do
            if changed then break end
            if applied[keys[j]] ~= c[keys[j]] then changed = true end
        end
        dirty[category.name], force[category.name] = changed, nil
    end
    if applied.__fontPath ~= S.GlobalFontPath() or applied.__fontRevision ~= S.FontRevision then
        dirty.texts = true
    end
    -- A new shape re-cuts the map, its rings and every plate.
    if applied.__shape ~= ShapeKey(applied) then dirty.geometry, dirty.drawer, dirty.texts = true, true, true end
    -- Sizes, borders and rows are snapped to the physical pixel (Host.lua).
    if applied.__pixel ~= MM.Pixel() then dirty.geometry, dirty.texts = true, true end
    return dirty
end
local function Commit(self)
    for key, value in pairs(self.config) do self.applied[key] = value end
    self.applied.__fontPath, self.applied.__fontRevision = S.GlobalFontPath(), S.FontRevision
    self.applied.__shape, self.applied.__shapeRevision = ShapeKey(self.applied), NS.Shape.Revision()
    self.applied.__profiles, self.applied.__pixel = NS.Registry.profiles, MM.Pixel()
end

local function AddonLoaded(_, _, name)
    if NS.IsMinimapButtonCollector(name) then
        -- Yield any buttons already in our drawer before the collector takes
        -- them (MBB on PLAYER_LOGIN). The normal Suite refresh defers protected
        -- work in combat.
        MM.ForgetButtonCollector()
        if M.active then
            MM.Force("drawer")
            MM.Force("input")
            -- The addon compartment returns from the drawer to its own slot.
            MM.Force("elements")
            S.Apply("minimap")
        end
    elseif name == "Blizzard_HybridMinimap" then
        if M.mapOwned then MM.ApplyHybrid() end
    elseif name == "Blizzard_TimeManager" then
        if M.mapOwned and not NS.IsCombatLocked() then MM.ApplyDecorations() end
    end
    -- Blizzard addons create more minimap buttons (queue eye, clock).
    if type(name) == "string" and name:find("^Blizzard_") then MM.Queue("rows") end
end
-- A new UI scale or resolution: one check a frame later, when Blizzard has applied it.
local function ScaleChanged() MM.Queue("scale") end
MM.flushers.scale = function()
    if M.applied.__pixel ~= MM.Pixel() then S.Apply("minimap") end
end
-- WoW Forever's skin swaps the mask when rotation changes; ours goes back on after it.
local function CVarChanged(_, _, name)
    if name == "rotateMinimap" and M.mapOwned then MM.Queue("mask") end
end
-- Placing the protected map waits for combat to end (geometry re-applies it).
MM.flushers.mask = function()
    if not M.mapOwned then return end
    if NS.IsCombatLocked() then
        MM.Force("geometry")
        S.Queue("minimap")
        return
    end
    MM.ApplyMap(true)
    MM.RefreshIcons()
end
MM.flushers.hoverSize = function()
    local width, height, active = MM.Dimensions()
    if width == MM.width and height == MM.height and active == MM.hoverGeometryActive then return end
    if NS.IsCombatLocked() then
        MM.Force("geometry")
        S.Queue("minimap")
        return
    end
    MM.ApplyHost()
    if S.MinimapDock.meter and S.RefreshMinimapMeter then S.RefreshMinimapMeter() end
    MM.ResizeZoomExtent()
    if M.mapOwned then
        MM.ApplyMap(true)
        MM.RefreshIcons()
    end
    MM.ApplyBorder()
    if M.config.showNorth then MM.ApplyNorth() end
    MM.LayoutElements()
    MM.LayoutDrawer()
    MM.ApplySpecialization()
    if M.stripVisible then MM.UpdateStripExtent() end
end
local function QueueHoverSize()
    MM.Queue("hoverSize")
end
MM.OnHover(function()
    if not M.active then return end
    local c = M.config
    if c.hoverResize and MM.hovered and not S.editMode and c.hoverModifier ~= 1 then
        MM.Listen("MODIFIER_STATE_CHANGED", "hoverSize", QueueHoverSize)
    else
        MM.Unlisten("MODIFIER_STATE_CHANGED", "hoverSize")
    end
    if c.hoverResize then QueueHoverSize() end
end)

function M:Enable()
    self.applied, self.force, self.dirty = {}, {}, {}
    self.mapOwned = false
    MM.ForgetButtonCollector()
    S.states.minimap.reloadRequired = nil
    MM.EnsureFrames()
    MM.HookMap()
    MM.WatchButtonInsets()
    MM.InstallShape()
    MM.Listen("ADDON_LOADED", "host", AddonLoaded)
    MM.Listen("PLAYER_ENTERING_WORLD", "elements", MM.ReassertElements)
    MM.Listen("UI_SCALE_CHANGED", "scale", ScaleChanged)
    MM.Listen("DISPLAY_SIZE_CHANGED", "scale", ScaleChanged)
    if NS.Client.isForever then MM.Listen("CVAR_UPDATE", "mask", CVarChanged) end
    S.SuppressHostElement("minimap", HOST_ELEMENT, true)
    MM.PrepareCapture()
    self:Refresh()
end

function M:Refresh()
    if NS.IsCombatLocked() then
        S.Queue("minimap")
        return
    end
    NS.HostBridge.WatchIconSkins("minimap", self.config.iconSkin ~= "CUSTOM")
    -- Reset replaces geometry with explicit defaults. An already-owned map
    -- must never defer first-enable capture over edits made after that reset.
    if self.mapOwned and not self.config.captured then S.Set("minimap", "captured", true) end
    MM.EnsureFrames()
    local dirty = Dirty(self)
    if dirty.geometry or dirty.position then MM.ApplyHost() end
    if dirty.meter or dirty.geometry or dirty.position then
        S.MinimapDock.SetMeter(self.config.meterWindow, self.config.meterSide, self.config.meterGap)
    end
    if dirty.opacity then MM.clip:SetAlpha((self.config.mapOpacity or 100) / 100) end
    if dirty.geometry and self.mapOwned then
        MM.ApplyMap(true)
        MM.RefreshIcons()
    end
    if not self.mapOwned then
        if NS.startingBeforeLockdown and self.config.captured then
            MM.Claim()
        else
            MM.Queue("claim")
        end
    end
    if dirty.border or dirty.geometry or MM.style:IconSkinChanged(self.config) then MM.ApplyBorder() end
    if dirty.input then
        MM.ApplyInput()
    elseif dirty.geometry then
        MM.ResizeZoomExtent()
    end
    if dirty.input or dirty.geometry or dirty.border then MM.ApplyNorth() end
    if dirty.elements or dirty.geometry then MM.LayoutElements() end
    -- Detached buttons and the quick bar's order are profile state, not settings.
    local relayout = dirty.geometry or self.applied.__profiles ~= NS.Registry.profiles
    if (dirty.drawer or relayout) and (self.config.quickStrip or self.stripVisible) then
        MM.QuickStrip(self.config)
    end
    if dirty.drawer then MM.ApplyDrawer() elseif relayout then MM.LayoutDrawer() end
    if dirty.portals then
        local portals = S.instances.dungeonPortals
        if portals and portals.active then portals:PlaceButton(self.config) end
    end
    if dirty.specialization or dirty.geometry then MM.ApplySpecialization() end
    if dirty.texts then MM.RefreshTexts() else MM.HideInfoTooltip() end
    MM.ApplyVisibility()
    MM.NotifyHover()
    Commit(self)
end

function M:Disable()
    NS.HostBridge.WatchIconSkins("minimap", false)
    if MM.style then MM.style:Hide() end
    MM.ReleaseTexts()
    MM.HideInfoTooltip()
    MM.ReleaseSpecialization()
    if self.stripVisible then MM.QuickStrip(nil) end
    MM.ReleaseDrawer()
    MM.ReleaseElements()
    MM.ReleaseInput()
    local lost = MM.ReleaseHost()
    MM.SyncDielInset()
    MM.RestoreButtonInsets()
    MM.RemoveShape()
    -- Blizzard's map and shape are back: its icons return to that edge.
    MM.RefreshIcons()
    MM.UnlistenAll()
    S.SuppressHostElement("minimap", HOST_ELEMENT, false)
    self.applied, self.force = {}, {}
    -- Stored in English; the menu translates statuses when it shows them.
    if lost then S.states.minimap.reloadRequired = "Reload the UI to restore Blizzard's minimap layout" end
end

function M:RegisterMovers()
    S.RegisterOwnedMover("minimap", "map", {
        label = S.BlizzardText("MINIMAP_LABEL", "Minimap"), order = 500,
        getFrame = function() return MM.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return MM.ANCHORS[M.config.point] or "TOPRIGHT" end,
        isEnabled = function() return M.active == true and MM.host ~= nil end,
        historyKeys = { "size" },
        extraControls = {
            { id = "size", label = "Size", kind = "number", min = 100, max = 600, step = 1,
                get = function() return S.Config("minimap").size end,
                set = function(value) return S.Set("minimap", "size", value) end },
        },
    })
end

-- Key bindings (MSUF_Suite/Core/Bindings.lua): hide the map for this
-- session, open or close the addon button drawer.
function M:ToggleShown() return MM.ToggleShown() end
function M:ToggleDrawer() return MM.ToggleDrawer() end

function S.CanShapeMinimap()
    return MM.Usable(_G.Minimap)
end

S.Install("minimap", M)
