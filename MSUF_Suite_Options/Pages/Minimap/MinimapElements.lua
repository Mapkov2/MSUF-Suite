local _, P = ...
-- What the minimap settings put on the minimap, per element of the preview
-- (the preview's layer keys): Active draws an element in the preview, Blocker
-- and ReasonText tell the parts list what keeps a part off besides its own
-- switch (MinimapAdapter.Blocker). The switch is the one truth of what the
-- preview draws: there is no preview-only hiding. Active is what the settings
-- say: an active element is drawn in full in the preview even when the live
-- minimap hides it right now (a mouseover button, a text that waits for a
-- condition), so it stays visible and movable.
local Suite, S, Tr = P.Suite, P.S, P.Tr
local ID = "minimap"
local Elements, Layers = {}, P.MinimapPreviewLayers
local Native = Suite.MinimapElements
P.MinimapElements = Elements

-- Presence kinds: the profile setting that puts the element on the minimap and
-- its "not on the minimap" value.
local function Bool(key) return { key = key, off = false } end
local function Choice(key, off) return { key = key, off = off } end

-- The map is always there; the player arrow and border have no switch of their
-- own, and the native event button has no setting at all.
Elements.LIST = {
    { key = "map", group = "map", locked = true },
    { key = "player", group = "map" },
    { key = "border", group = "map" },
    { key = "shadow", group = "map", presence = Bool("shadowShown") },
    { key = "ornament", group = "map", presence = Choice("styleTexture", Suite.MinimapStyleTexture.NONE) },
    { key = "glow", group = "map", presence = Bool("styleGlow") },
    { key = "backdrop", group = "map", presence = Bool("styleBackdrop") },
    { key = "clock", group = "texts", presence = Bool("infoClock") },
    { key = "fps", group = "texts", presence = Bool("infoFPS") },
    { key = "latency", group = "texts", presence = Bool("infoLatency") },
    { key = "coordinates", group = "texts", presence = Bool("infoCoordinates") },
    { key = "durability", group = "texts", presence = Bool("infoDurability") },
    { key = "location", group = "texts", presence = Bool("infoLocation") },
    { key = "weather", group = "texts", presence = Bool("infoWeather") },
    { key = "difficultyText", group = "texts", presence = Bool("infoDifficulty") },
    { key = "calendarDay", group = "texts", presence = Bool("infoCalendarDay") },
    { key = "tracking", group = "blizzard", presence = Bool("showTracking") },
    { key = "calendar", group = "blizzard", presence = Bool("showCalendar") },
    { key = "mail", group = "blizzard", presence = Bool("showMail") },
    { key = "crafting", group = "blizzard", presence = Bool("showCrafting") },
    { key = "compartment", group = "blizzard", presence = Bool("showCompartment") },
    { key = "difficulty", group = "blizzard", presence = Bool("showDifficulty") },
    { key = "externalEvent", group = "blizzard", presence = Bool("showExternalEvent") },
    { key = "queueStatus", group = "blizzard", presence = Bool("queueStatusEnabled") },
    { key = "dungeon", group = "blizzard", presence = Bool("dungeonButton") },
    { key = "zoom", group = "blizzard", presence = Choice("zoomButtons", Suite.MinimapZoomButtons.HIDE) },
    { key = "compass", group = "blizzard", presence = Bool("showNorth") },
}
-- The expansion button and the specialization menu are Retail's.
local RETAIL = not Suite.Client.isForever
local function Add(def) Elements.LIST[#Elements.LIST + 1] = def end
if RETAIL then Add({ key = "folio", group = "buttons", presence = Choice("showLanding", Suite.MinimapLanding.NEVER) }) end
Add({ key = "addons", group = "buttons", presence = Bool("collectButtons") })
if RETAIL then Add({ key = "portals", group = "buttons" }) end
if RETAIL then Add({ key = "specialization", group = "buttons", presence = Bool("specButton") }) end
Elements.BY_KEY = {}
for _, def in ipairs(Elements.LIST) do Elements.BY_KEY[def.key] = def end

-- The native frame each Blizzard button mirrors.
local NATIVE = { tracking = "Tracking", calendar = "Calendar", mail = "Mail", crafting = "Crafting",
    compartment = "Compartment", difficulty = "Difficulty", externalEvent = "ExternalEvent", queueStatus = "QueueStatus" }

-- Whether this client has the element at all: a Blizzard button needs its native
-- frame (until the native UI is ready, every button is assumed there).
function Elements.Applies(_, def)
    local key = def.key
    if key == "weather" then
        return P.Get(ID, "infoWeather") == true or not S.CanShowMinimapInfo or S.CanShowMinimapInfo("Weather")
    end
    if key == "specialization" then return Suite.CanShowMinimapSpecialization() end
    local native = NATIVE[key]
    if not native then return true end
    if S.MinimapElementAvailable and not S.MinimapElementAvailable(native) then return false end
    return Native.Frame(native) ~= nil or not Native.Ready()
end

-- The shadow's size when its switch turns it on: the stored one, or a visible one where it is 0.
local SHADOW_SIZE = 8
function Elements.ShadowOnSize(config)
    local size = config.shadowSize or 0
    return size > 0 and size or SHADOW_SIZE
end

-- The setting that puts the element on the minimap and whether it is on. Nil
-- key: the element has no switch of its own. A shadow of size 0 reads as off.
function Elements.Presence(_, def, config)
    local spec = def.presence
    local rule = spec and P.catalog[ID].rules[spec.key]
    if not rule then return nil end
    local c = config or S.Config(ID)
    local value = c[spec.key]
    if value == nil then value = rule.default end
    local on = value ~= spec.off
    if def.key == "shadow" then on = on and (c.shadowSize or 0) > 0 end
    return spec.key, on, rule
end

-- Choice settings remember their last "on" value for the session, so taking an
-- element off and back on keeps its mode.
local restore = setmetatable({}, { __mode = "k" })

-- The value that puts the element back: a switch turns on; a choice returns to
-- the mode it had before, else to its default, else to the second choice.
local function OnValue(config, key, off, rule)
    if off == false then return true end
    local kept = restore[config]
    if kept and kept[key] then return kept[key] end
    if rule.default ~= off then return rule.default end
    return 2
end

-- What keeps an element off besides the layer's own setting: a setting key, a
-- table for a reason that is no setting (Elements.ReasonText) or nil.
local function Extra(key, c)
    if key == "player" then return Layers.Blocked("map", c) end
    if key == "shadow" and c.iconSkin and c.iconSkin ~= "CUSTOM" then return "iconSkin" end
    if key == "ornament" and c.styleTexture == Suite.MinimapStyleTexture.CUSTOM and (c.styleTexturePath or "") == "" then
        return "styleTexturePath"
    end
    if key == "calendar" and c.infoCalendarDay then return "infoCalendarDay" end
    if key == "compartment" and Suite.MinimapCompartmentInDrawer(c) then return { moved = "addons" } end
    if key == "queueStatus" then
        if c.queueStatusHidden then return "queueStatusHidden" end
        if c.dungeonButton then return { moved = "dungeon" } end
    end
    if key == "compass" and c.rotate == Suite.MinimapRotate.BLIZZARD then
        local rotating = GetCVarBool("rotateMinimap")
        if not (Suite.Public(rotating) and rotating == true) then return "rotate" end
    end
    if key == "addons" then
        local collector = Suite.MinimapButtonCollector()
        if collector then return { collector = collector } end
    end
end

-- The settings as + would leave them, the element's own switch on. The layer
-- answers to that switch while it is off, which would hide every other reason.
local function WithSwitchOn(def, config)
    local key, on, rule = Elements.Presence(nil, def)
    if not key or on then return config end
    local values = { [key] = OnValue(config, key, def.presence.off, rule) }
    if def.key == "shadow" then values.shadowSize = Elements.ShadowOnSize(config) end
    return setmetatable(values, { __index = config })
end

-- What keeps the element off besides its own switch (the switch alone, when
-- nothing else does, is no blocker: + then changes what the minimap shows).
function Elements.Blocker(_, def)
    local config = WithSwitchOn(def, S.Config(ID))
    return Layers.Blocked(def.key, config) or Extra(def.key, config)
end

-- Whether the minimap shows the element, and the setting that hides it.
function Elements.On(owner, def, config)
    if def.key == "portals" then return P.MinimapAdapter.PortalsOn() end
    local key, on = Elements.Presence(owner, def, config)
    if key and not on then return false, key end
    local c = config or S.Config(ID)
    local blocker = Layers.Blocked(def.key, c) or Extra(def.key, c)
    if blocker then return false, blocker end
    return true
end

-- Elements the settings can never show: the native event button appears when
-- Blizzard shows it.
local NO_SAMPLE = { externalEvent = true }

-- Whether the settings put the element on the minimap and the preview draws it
-- even where the live minimap hides it for now. The drawer has nothing to show
-- while the runtime collected no button.
function Elements.Active(owner, key, config)
    local def = Elements.BY_KEY[key]
    if not def or NO_SAMPLE[key] or not Elements.Applies(owner, def) then return false end
    if key == "addons" and S.MinimapDrawerPreviewSource and S.MinimapDrawerPreviewSource() == false then return false end
    return (Elements.On(owner, def, config))
end

local MOVED_TO = { addons = "Addon drawer", dungeon = "Group finder" }

-- The reason shown on an element another setting keeps off.
function Elements.ReasonText(blocker)
    if type(blocker) == "table" and blocker.moved then return Tr("Shown in: %s"):format(Tr(MOVED_TO[blocker.moved])) end
    if type(blocker) == "table" then return Tr("%s manages your addon buttons while it is loaded."):format(blocker.collector) end
    local rule = type(blocker) == "string" and P.catalog[ID].rules[blocker]
    if rule then return Tr("Off because: %s"):format(Tr(rule.label or blocker)) end
    return Tr("Unavailable with the current settings.")
end

