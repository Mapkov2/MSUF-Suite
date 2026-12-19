local _, NS = ...
-- The shape resolver: the family ("square", "rounded", "slanted"), corner size (1-3) and slant lean (1-2) each
-- Suite target draws with (STYLE > Shapes, Catalog/Shapes.lua). Values are kept per generation, which goes up once
-- when an apply changed a shape setting (S.Apply calls Shape.Applying first) and once per pass over every module,
-- so a read after a change is fresh and a warm read costs one compare. A direct edit refreshes the targets it reaches through
-- their modules' own apply; nothing here walks frames, listens to events or runs timers.
local Shape = {}
NS.Shape = Shape
local Targets = NS.ShapeTargets
local ID, LIKE = "shapes", 1
local FAMILIES = { "square", "rounded", "slanted" }
local LABELS = { square = "Square", rounded = "Rounded", slanted = "Slanted", mixed = "Mixed" }
local generation, pass = 0, 0
local byId, global, done = {}, { gen = -1 }, {}
-- Module id -> the shape keys its apply can change; module id -> their values at its last apply.
local watched, seen = { [ID] = { "family", "size", "lean" } }, {}
for _, target in ipairs(Targets) do
    byId[target.id] = target
    if target.key then
        watched[target.owner] = watched[target.owner] or {}
        table.insert(watched[target.owner], target.key)
    end
end

local function Config(id) return NS.Suite.Config(id) end

-- The target's own choice: 1 Like everything, 2 Square, 3 Rounded, 4 Slanted.
local function Own(target) return target.key and Config(target.owner)[target.key] or LIKE end

function Shape.Revision() return generation end

function Shape.Global()
    if global.gen ~= generation then
        local config = Config(ID)
        global.family, global.size, global.lean = FAMILIES[config.family], config.size, config.lean
        global.gen = generation
    end
    return global.family, global.size, global.lean
end

-- The target `id` as the Shapes page lists it (IsOwn, OwnLabel, Reset, Open; owner, key, label, page).
function Shape.Target(id) return assert(byId[id], "unknown shape target") end
local Target = Shape.Target

-- The target's own choice, or the global family while it is Like everything.
function Shape.Family(id)
    local target = Target(id)
    if target.gen ~= generation then
        local own = Own(target)
        target.family = own ~= LIKE and FAMILIES[own - 1] or (Shape.Global())
        target.gen = generation
    end
    return target.family
end

-- Size and lean are the page's for every target; only the family has a choice per module.
function Shape.Size(id)
    Target(id)
    local _, size = Shape.Global()
    return size
end

function Shape.Lean(id)
    Target(id)
    local _, _, lean = Shape.Global()
    return lean
end

-- Whether the target `id` has an own family choice (not Like everything).
function Shape.IsExplicit(id) return Own(Target(id)) ~= LIKE end

-- The Skin's Round all windows while the Skin draws the Suite's windows. A window target (Catalog/Shapes.lua
-- `window`) that is Like everything keeps it, as before Shapes (lead decision D-W1, ShapeArt.WindowFor).
function Shape.RoundsAllWindows()
    local engine = NS.Skin.LoadedEngine()
    local geometry = engine and engine.DB and engine.DB.geometry
    return geometry ~= nil and geometry.roundWindows == true and NS.Skin.WindowsEnabled() == true
end

-- A window target that is Like everything while the Skin rounds all windows: that is its own shape, and only
-- Skinning turns it off (its Own chip opens Skinning; Reset refuses). false for any other id, MSUF's row included.
function Shape.RoundedBySkin(id)
    local target = byId[id]
    return target ~= nil and target.window == true and Own(target) == LIKE and Shape.RoundsAllWindows()
end

------------------------------------------------------------------ change routing
-- A part of MSUF's frames draws the shape `family` when its family matches; size counts for rounded, lean for
-- slanted.
local function Same(family, size, lean, f, s, l)
    return f == family and (family ~= "rounded" or s == size) and (family ~= "slanted" or l == lean)
end

local function Refresh(target)
    local S = NS.Suite
    for _, consumer in ipairs(target.consumers) do
        if done[consumer] ~= pass then
            done[consumer] = pass
            if S.states[consumer].active then S.Apply(consumer, true) end
        end
    end
end

-- MSUF's parts that drew the previous global shape draw the new one: all of them in one core Set (part nil), else
-- each.
local function FollowCore(before)
    local frames = NS.HostBridge.FrameShapes()
    if not frames then return end
    local family, size, lean = Shape.Global()
    local parts, follow = frames.Parts(), {}
    for _, part in ipairs(parts) do
        if Same(FAMILIES[before.family], before.size, before.lean, frames.Get(part)) then follow[#follow + 1] = part end
    end
    if #follow > 0 and #follow == #parts then return frames.Set(nil, family, size, lean) end
    for _, part in ipairs(follow) do frames.Set(part, family, size, lean) end
end

-- Whether writing the Shapes settings `keys` (key -> value) moves MSUF's frames (FollowCore): a family, size or
-- lean write while a part draws the page's shape. The menu gives only such a write an undo step over every addon;
-- any other stays in the Suite's own, the cheaper one.
function Shape.MovesCore(keys)
    local frames = (keys.family or keys.size or keys.lean) and NS.HostBridge.FrameShapes()
    if not frames then return false end
    local family, size, lean = Shape.Global()
    for _, part in ipairs(frames.Parts()) do
        if Same(family, size, lean, frames.Get(part)) then return true end
    end
    return false
end

-- A global family change reaches every target that follows it, a size change every target that is not square
-- and a lean change every slanted one (size and lean are global for all), a target's own choice only that target.
-- The module `id` applies itself next, so it is not refreshed here.
local function Route(id, config, before)
    pass = pass + 1
    done[id] = pass
    local global = id == ID
    local family = global and config.family ~= before.family
    local size, lean = global and config.size ~= before.size, global and config.lean ~= before.lean
    for _, target in ipairs(Targets) do
        local own, drawn = Own(target), Shape.Family(target.id)
        if family and own == LIKE or size and drawn ~= "square" or lean and drawn == "slanted"
            or target.key and target.owner == id and own ~= before[target.key] then
            Refresh(target)
        end
    end
    if family or size or lean then FollowCore(before) end
end

-- The skin draws the windows and controls (Skin.ApplySuiteShapes, MapkoSkin.lua, ignores a repeat). It takes their
-- shapes before any module that paints with them applies.
local function PushSkin()
    local _, size, lean = Shape.Global()
    NS.Skin.ApplySuiteShapes(Shape.Family("windows"), Shape.Family("controls"), size, lean)
end

-- MSUF's Frame shape page links back here; set further down, offered at the first pass that finds MSUF's frames.
local OfferFollowSource

-- A pass over every module (S.ApplyAll: login, profile switch, undo, import) reads the profile it applies.
function Shape.Pass()
    generation = generation + 1
    PushSkin()
    OfferFollowSource()
end

-- From S.Apply (isolated) before the module applies. A direct edit that changed a shape setting bumps the
-- generation once and routes; a pass only takes the values (Shape.Pass bumped at its start) and leaves MSUF's own
-- frames to their profile.
function Shape.Applying(id, catalogPass)
    local keys = watched[id]
    if not keys then return end
    local config, before = Config(id), seen[id]
    if not before then
        before = {}
        seen[id] = before
    end
    local changed = false
    for _, key in ipairs(keys) do changed = changed or config[key] ~= before[key] end
    local direct = changed and not catalogPass
    if direct then generation = generation + 1 end
    if id == ID then PushSkin() end
    if direct and next(before) then Route(id, config, before) end
    for _, key in ipairs(keys) do before[key] = config[key] end
end

------------------------------------------------------------------ the Shapes page's list
-- One label for several: the same one, or Mixed.
local function Merge(label, add)
    if not label or label == add then return add or label end
    return add and "Mixed" or label
end

-- The setting keys a legacy entry's pattern matches in its module (every bar, view and plate type), in declaration
-- order, found at its first read; a skin entry names its one key.
local function Keys(target, entry)
    local keys = entry.keys
    if keys then return keys end
    keys = {}
    if entry.skin then
        keys[1] = entry[1]
    else
        for _, rule in ipairs(NS.SuiteCatalog[entry.module or target.owner].controls) do
            if rule.key:find(entry[1]) then keys[#keys + 1] = rule.key end
        end
    end
    assert(#keys > 0, target.id .. " legacy pattern matches nothing: " .. entry[1])
    entry.keys = keys
    return keys
end

-- A legacy setting's value, default and choice labels; nil while the skin engine that holds it is not loaded.
-- A skin entry's default comes from its engine Geometry function when it names one (the active look's value).
local function Legacy(target, entry, key)
    if entry.skin then
        local engine = NS.Skin.LoadedEngine()
        local settings = engine and engine.DB and engine.DB[entry.skin]
        if not settings then return nil end
        return settings[key], entry.default and engine.Geometry[entry.default]() or engine.Defaults[entry.skin][key]
    end
    local module = entry.module or target.owner
    local rule = NS.SuiteCatalog[module].rules[key]
    return Config(module)[key], rule.default, rule.choices
end

local Entry = {}
Entry.__index = Entry

function Entry:IsOwn()
    if Own(self) ~= LIKE or Shape.RoundedBySkin(self.id) then return true end
    for _, entry in ipairs(self.legacy) do
        for _, key in ipairs(Keys(self, entry)) do
            local value, default = Legacy(self, entry, key)
            if value ~= default then return true end
        end
    end
    return false
end

-- What the target shows: its own choice and every legacy shape it keeps, else the family it follows (English).
function Entry:OwnLabel()
    local own = Own(self)
    local label = own ~= LIKE and LABELS[FAMILIES[own - 1]] or Shape.RoundedBySkin(self.id) and LABELS.rounded
        or nil
    for _, entry in ipairs(self.legacy) do
        for _, key in ipairs(Keys(self, entry)) do
            local value, default, choices = Legacy(self, entry, key)
            if value ~= default and entry.on ~= false then label = Merge(label, choices and choices[value] or entry.on) end
        end
    end
    return label or LABELS[Shape.Family(self.id)]
end

-- Like everything again and every legacy shape setting at its default, each through the settings it belongs to
-- (one ResetKeys per module).
function Entry:Reset()
    if NS.InCombat() or Shape.RoundedBySkin(self.id) then return false end
    local values = { [self.owner] = {} }
    if self.key then values[self.owner][self.key] = LIKE end
    for _, entry in ipairs(self.legacy) do
        local module = entry.module or self.owner
        for _, key in ipairs(Keys(self, entry)) do
            local value, default = Legacy(self, entry, key)
            if not entry.skin then
                values[module] = values[module] or {}
                values[module][key] = default
            elseif value ~= default then
                NS.Skin.LoadedEngine().Theme[entry.set](key, default)
            end
        end
    end
    local reset = true
    for module, keys in pairs(values) do
        if next(keys) then reset = NS.Suite.ResetKeys(module, keys) and reset end
    end
    return reset
end

function Entry:Open()
    return NS.Menu.Open(self.page, self.page == "suite_qualityOfLife" and self.owner or nil)
end

for _, target in ipairs(Targets) do setmetatable(target, Entry) end

-- MSUF's unit and group frames as one row: own while a part draws another shape than the page.
local Core = {}
Core.__index = Core
local core = setmetatable({ id = "frames", label = "Unit and group frames (MSUF)" }, Core)

function Core:IsOwn()
    local frames, family, size, lean = NS.HostBridge.FrameShapes(), Shape.Global()
    for _, part in ipairs(frames.Parts()) do
        if not Same(family, size, lean, frames.Get(part)) then return true end
    end
    return false
end

function Core:OwnLabel()
    local frames, label = NS.HostBridge.FrameShapes(), nil
    for _, part in ipairs(frames.Parts()) do label = Merge(label, LABELS[(frames.Get(part))]) end
    return label or LABELS[(Shape.Global())]
end

function Core:Reset()
    if NS.InCombat() then return false end
    return NS.HostBridge.FrameShapes().Set(nil, Shape.Global())
end

-- MSUF's All frames > Frame shape, through the host's own Open.
function Core:Open()
    return NS.HostBridge.OpenFrameShapeSettings()
end

-- The line above MSUF's All frames > Frame shape rows (GetFrameShapes().SetFollowSource): whether MSUF's frames follow
-- this page, kept per shape and frame-shape revision; a click opens STYLE > Shapes. Constant strings: a read
-- allocates nothing.
local FOLLOWS = { square = "Follows Shapes: Square", rounded = "Follows Shapes: Rounded", slanted = "Follows Shapes: Slanted" }
local KEEPS = { square = "Own shape (Shapes: Square)", rounded = "Own shape (Shapes: Rounded)",
    slanted = "Own shape (Shapes: Slanted)" }
local follow = { gen = -1, revision = -1 }
local followSource = {
    Line = function()
        local revision = NS.HostBridge.FrameShapes().Revision()
        if follow.gen ~= generation or follow.revision ~= revision then
            follow.gen, follow.revision = generation, revision
            local family = Shape.Global()
            follow.text = NS.Suite.Availability(ID) and (core:IsOwn() and KEEPS or FOLLOWS)[family] or nil
        end
        return follow.text
    end,
    Open = function()
        if not NS.InCombat() then NS.Menu.Open("suite_shapes") end
    end,
}

-- Once per session; a host without SetFollowSource gets no line, a pass before MSUF's frames exist tries again.
local followOffered
function OfferFollowSource()
    local frames = not followOffered and NS.HostBridge.FrameShapes()
    if not frames then return end
    followOffered = true
    local offer = frames.SetFollowSource
    if offer then offer(followSource) end
end

-- Every target in the page's order; MSUF's row after Buttons and switches on hosts that hand out frame shapes.
local lists = {}
function Shape.Targets()
    local withCore = NS.HostBridge.FrameShapes() ~= nil
    local list = lists[withCore]
    if list then return list end
    list = {}
    for index, target in ipairs(Targets) do
        list[#list + 1] = target
        if withCore and index == 2 then list[#list + 1] = core end
    end
    lists[withCore] = list
    return list
end
