local _, NS = ...
-- The shape resolver: the family ("square", "rounded", "slanted"), its strength (Roundness or Slant strength, 1-5)
-- and slant lean (1-2) each Suite target draws with (STYLE > Shapes, Catalog/Shapes.lua). Values are kept per
-- generation, which goes up once
-- when an apply changed a shape setting (S.Apply calls Shape.Applying first) and once per pass over every module,
-- so a read after a change is fresh and a warm read costs one compare. A direct edit refreshes the targets it reaches through
-- their modules' own apply; nothing here walks frames, listens to events or runs timers.
local Shape = {}
NS.Shape = Shape
local Targets = NS.ShapeTargets
local ID, LIKE = "shapes", 1
local FAMILIES = { "square", "rounded", "slanted" }
local LABELS = { square = "Square", rounded = "Rounded", slanted = "Slanted", mixed = "Mixed", own = "Other" }
local generation, pass = 0, 0
local byId, global, done = {}, { gen = -1 }, {}
-- Module id -> the shape keys its apply can change; module id -> their values at its last apply.
local watched, seen = { [ID] = { "family", "roundness", "slant", "lean", "aurasShape" } }, {}
for _, target in ipairs(Targets) do
    byId[target.id] = target
    if target.key then
        watched[target.owner] = watched[target.owner] or {}
        table.insert(watched[target.owner], target.key)
    end
    if target.extra then
        watched[target.owner] = watched[target.owner] or {}
        table.insert(watched[target.owner], target.extra)
    end
end

local function Config(id) return NS.Suite.Config(id) end

-- The target's own choice: 1 Like everything, 2 Square, 3 Rounded, 4 Slanted.
local function Own(target) return target.key and Config(target.owner)[target.key] or LIKE end

-- Optional sub-element shape choice (e.g. Chat's Input shape): its family when explicit, else nil.
local function Extra(target)
    local choice = target.extra and Config(target.owner)[target.extra]
    return choice and choice ~= LIKE and FAMILIES[choice - 1] or nil
end

function Shape.Revision() return generation end

-- The page's family, the strength it draws with (Roundness while Square) and lean.
function Shape.Global()
    if global.gen ~= generation then
        local config = Config(ID)
        global.family, global.lean = FAMILIES[config.family], config.lean
        global.roundness, global.slant = config.roundness, config.slant
        global.size = global.family == "slanted" and config.slant or config.roundness
        global.gen = generation
    end
    return global.family, global.size, global.lean
end

-- The page's strength of `family`: its Slant strength for "slanted", else its Roundness.
function Shape.Strength(family)
    Shape.Global()
    return family == "slanted" and global.slant or global.roundness
end

-- The target `id` as the Shapes page lists it (IsOwn, OwnLabel, Reset, Open; owner, key, label, page).
function Shape.Target(id) return assert(byId[id], "unknown shape target") end
local Target = Shape.Target

local function FamilyFor(own)
    return FAMILIES[own - 1] or (Shape.Global())
end

-- The target's own choice, or the global family while it is Like everything.
function Shape.Family(id, trial)
    local target = Target(id)
    -- An editor trial must not populate the shared target cache.
    if trial then return FamilyFor(trial) end
    if target.gen ~= generation then
        local own = Own(target)
        target.family, target.own = FamilyFor(own), own
        target.size = Shape.Strength(target.family)
        target.gen = generation
    end
    return target.family
end

-- The page's strength of the family the target draws (an own Slanted under a Rounded page: the Slant strength); the
-- strengths and lean are the page's for every target, only the family has a choice per module.
function Shape.Size(id)
    local target = Target(id)
    if target.gen ~= generation then Shape.Family(id) end
    return target.size
end

function Shape.Lean(id)
    Target(id)
    local _, _, lean = Shape.Global()
    return lean
end

-- Whether the target `id` has an own family choice (not Like everything).
function Shape.IsExplicit(id) return Own(Target(id)) ~= LIKE end

-- The Skin's Round all windows switch while the Skin draws the Suite's windows.
local function SkinRoundsAll()
    local engine = NS.Skin.LoadedEngine()
    local geometry = engine and engine.DB and engine.DB.geometry
    return geometry ~= nil and geometry.roundWindows == true and NS.Skin.WindowsEnabled() == true
end

-- That switch, unless Windows and menus has an own shape (it wins over the switch, Geometry.lua WindowCorner). A
-- window target (Catalog/Shapes.lua `window`) that is Like everything keeps it, as before Shapes (lead decision
-- D-W1, ShapeArt.WindowFor).
function Shape.RoundsAllWindows()
    if not SkinRoundsAll() then return false end
    Shape.Family("windows")
    return Target("windows").own == LIKE
end

-- A window target that is Like everything while the Skin rounds all windows: that is its own shape, and only
-- Skinning turns it off (its Own chip opens Skinning; Reset refuses). false for any other id, MSUF's row included.
function Shape.RoundedBySkin(id)
    local target = byId[id]
    return target ~= nil and target.window == true and Own(target) == LIKE and Shape.RoundsAllWindows()
end

------------------------------------------------------------------ MSUF's frames and aura icons
-- A version 1 core's corner size for each Roundness (strength 2, 2, 3, 3, 5: steps 1 and 4 draw as 2 and 3 there).
local OLD_SIZE = { 1, 1, 2, 2, 3 }

-- MSUF's frame-shape Set arguments (HOST_API_SPEC frame shapes, version 2) for `family` under the page values
-- `config` (the settings, or as the last apply saw them): the family, a version 1 core's size (rounded), the lean
-- (slanted) and the strength a version 2 core writes (Roundness or Slant strength; nil for square).
local function Args(config, family)
    local rounded, slanted = family == "rounded", family == "slanted"
    return family, rounded and OLD_SIZE[config.roundness] or nil, slanted and config.lean or nil,
        rounded and config.roundness or slanted and config.slant or nil
end
local function PageArgs(config) return Args(config, FAMILIES[config.family]) end

-- The arguments for `family` with the page's values: what the MSUF row's picks and Reset write.
function Shape.CoreArgs(family) return Args(Config(ID), family) end

-- The aura icons' family: their own choice, else the page's.
local function AuraFamily(config)
    local own = config.aurasShape
    return own ~= LIKE and FAMILIES[own - 1] or FAMILIES[config.family]
end

-- Their arguments: those of their family without the version 1 size (the icons' corners come with the strength).
local function IconArgs(config)
    local family = AuraFamily(config)
    local _, _, lean, strength = Args(config, family)
    return family, nil, lean, strength
end

-- Whether a reading (Get: family, size, lean, strength) draws what the arguments f, s, l, t give: the family; for
-- rounded the strength (a version 1 core reads none: the size), for slanted the lean and a version 2 core's strength.
local function Same(f, s, l, t, family, size, lean, strength)
    if family ~= f then return false end
    if f == "rounded" then return strength == nil and size == s or strength ~= nil and strength == t end
    return f ~= "slanted" or lean == l and (strength == nil or strength == t)
end

-- Whether the core's `part` shows what `build` (PageArgs, IconArgs) gives for the page values `config`.
local function Shows(frames, part, build, config)
    local f, s, l, t = build(config)
    return Same(f, s, l, t, frames.Get(part))
end

-- Whether `build` gives other arguments for the page values `a` than for `b`.
local function Moved(build, a, b)
    local f, s, l, t = build(a)
    local f2, s2, l2, t2 = build(b)
    return f ~= f2 or s ~= s2 or l ~= l2 or t ~= t2
end

-- The core offers MSUF's aura icons as a part outside Parts() (Label("auras") is not nil).
local function Offered(frames) return frames ~= nil and frames.Label ~= nil and frames.Label("auras") ~= nil end

-- Search and the page must offer the same controls on hosts without Aura icons.
function NS.SuiteCatalog.shapes.controlAvailable(rule)
    return rule.key ~= "aurasShape" or Offered(NS.HostBridge.FrameShapes())
end

-- After a page change: MSUF's parts that drew the previous page shape draw the new one (all of them in one core Set,
-- part nil, else each), and the aura icons what their choice gives now: always after a new choice, else while they
-- still show the previous one (a shape set in MSUF's own menu stays). Every reading comes before the first write: a
-- version 2 core keeps one Slant strength for both.
local function FollowCore(config, before)
    local frames = NS.HostBridge.FrameShapes()
    if not frames then return end
    local parts, follow = frames.Parts(), {}
    if Moved(PageArgs, before, config) then
        for _, part in ipairs(parts) do
            if Shows(frames, part, PageArgs, before) then follow[#follow + 1] = part end
        end
    end
    local auras = Offered(frames) and (config.aurasShape ~= before.aurasShape
        or Moved(IconArgs, before, config) and Shows(frames, "auras", IconArgs, before))
    if #follow > 0 and #follow == #parts then
        frames.Set(nil, PageArgs(config))
    else
        for _, part in ipairs(follow) do frames.Set(part, PageArgs(config)) end
    end
    if auras then frames.Set("auras", IconArgs(config)) end
end

-- Whether writing the Shapes settings `keys` (key -> value) moves MSUF's frames or aura icons (FollowCore): an aura
-- icons choice the core offers, a family, strength or lean write while a part or the aura icons show the page
-- values. The menu gives only such a write an undo step over every addon; any other stays in the Suite's own.
function Shape.MovesCore(keys)
    local frames = NS.HostBridge.FrameShapes()
    if not frames then return false end
    local offered = Offered(frames)
    if keys.aurasShape and offered then return true end
    if not (keys.family or keys.roundness or keys.slant or keys.lean) then return false end
    local config = Config(ID)
    for _, part in ipairs(frames.Parts()) do
        if Shows(frames, part, PageArgs, config) then return true end
    end
    return offered and Shows(frames, "auras", IconArgs, config)
end

------------------------------------------------------------------ change routing
local function Refresh(target)
    local S = NS.Suite
    for _, consumer in ipairs(target.consumers) do
        if done[consumer] ~= pass then
            done[consumer] = pass
            if S.states[consumer].active then S.Apply(consumer, true) end
        end
    end
end

-- A batch can change the shape and start Chat together. Its controls need the result of that start.
local function RefreshChatControls()
    pass = pass + 1
    done.chat = pass
    Refresh(byId.chat)
end

-- A global family change reaches every target that follows it, a Roundness change every target that draws rounded,
-- a Slant strength or lean change every slanted one (they are the page's for all), a target's own choice only that
-- target. The windows taking or dropping an own shape under Round all windows also reach the window targets that
-- follow the page (RoundsAllWindows). The module `id` applies itself next, so it is not refreshed here.
local function Route(id, config, before)
    if id == "chat" then
        if config.uiShape ~= before.uiShape then return RefreshChatControls end
        return
    end
    pass = pass + 1
    done[id] = pass
    local global = id == ID
    local chat = global and NS.Suite.instances.chat
    local wasActive = chat and chat.active
    local family = global and config.family ~= before.family
    local rounded = global and config.roundness ~= before.roundness
    local slanted = global and (config.slant ~= before.slant or config.lean ~= before.lean)
    local key = byId.windows.key
    local roundAll = global and (config[key] == LIKE) ~= (before[key] == LIKE) and SkinRoundsAll()
    for _, target in ipairs(Targets) do
        local own, drawn, extra = Own(target), Shape.Family(target.id), Extra(target)
        if family and own == LIKE or rounded and (drawn == "rounded" or extra == "rounded")
            or slanted and (drawn == "slanted" or extra == "slanted")
            or roundAll and target.window and own == LIKE
            or target.key and target.owner == id and own ~= before[target.key] then
            Refresh(target)
        end
    end
    -- Native aura rows follow global shapes independently of MSUF unit frames.
    if family or rounded and config.family == 2 or slanted and config.family == 3 then
        local suite = NS.Suite
        if suite.states.playerAuras.active then suite.Apply("playerAuras", true)
        elseif suite.states.playerAuraSkins.active then suite.Apply("playerAuraSkins", true) end
    end
    if global then FollowCore(config, before) end
    -- A windows-only change can stop Chat without repainting the messenger.
    if wasActive and not chat.active and done.chat == pass and done.chatMessenger ~= pass then
        return chat.RefreshMessengerStatus
    end
end

-- The skin draws the windows and controls (Skin.ApplySuiteShapes, MapkoSkin.lua, ignores a repeat). It takes their
-- shapes before any module that paints with them applies, and whether each is the target's own: that wins over the
-- Skin's own shape settings. A Square they only follow is nil, today's look; an own Square draws no corner. The
-- window strength and control roundness can belong to different families.
local function SkinFamily(id)
    local family = Shape.Family(id)
    local own = Target(id).own ~= LIKE
    return (own or family ~= "square") and family or nil, own
end

local function PushSkin()
    local windows, ownWindows = SkinFamily("windows")
    local controls, ownControls = SkinFamily("controls")
    NS.Skin.ApplySuiteShapes(windows, controls, Shape.Size("windows"), Shape.Lean("windows"), ownWindows, ownControls,
        controls == "rounded" and Shape.Size("controls") or nil)
end

-- Whether a Suite target draws `family` or the aura icons' choice gives it: the Shapes page shows that family's
-- strength while one does (lead decision D-S3). Kept per generation.
local draws = { gen = -1 }
function Shape.Draws(family)
    if draws.gen ~= generation then
        draws.gen, draws.square, draws.rounded, draws.slanted = generation, false, false, false
        for _, target in ipairs(Targets) do
            draws[Shape.Family(target.id)] = true
            local extra = Extra(target)
            if extra then draws[extra] = true end
        end
        if Offered(NS.HostBridge.FrameShapes()) then draws[AuraFamily(Config(ID))] = true end
    end
    return draws[family] == true
end

-- MSUF's Frame shape page links back here; set further down, offered at the first pass that finds MSUF's frames.
local OfferFollowSource

-- A pass over every module (S.ApplyAll: login, profile switch, undo, import) reads the profile it applies.
function Shape.Pass()
    generation = generation + 1
    -- Publish the skin and remember the profile together. A long login
    -- can stop before the settings-only Shapes entry at the catalog's end.
    Shape.Applying(ID, true)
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
    local after = direct and next(before) and Route(id, config, before)
    for _, key in ipairs(keys) do before[key] = config[key] end
    return after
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
            if value ~= default and entry.on ~= false and not (entry.skin and own ~= LIKE) then
                label = Merge(label, choices and choices[value] or entry.on)
            end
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

-- The owner's settings a pick of `value` writes (a module's Shape row, the Shapes page's dropdown): the choice, and
-- each old shape setting of the owner that keeps a shape back at its default, so the module draws the pick (Square:
-- every old shape switch off). The Skin's stay as set (Round all windows, its control shape; Skinning shows them, and
-- an own choice draws over them: Geometry.lua WindowCorner and ShapeFor), and so do another module's (a battle res
-- card's sizes) and a setting that only steers another (on = false).
function Entry:Pick(value)
    local values = { [self.key] = value }
    for _, entry in ipairs(self.legacy) do
        if not (entry.skin or entry.module or entry.on == false) then
            for _, key in ipairs(Keys(self, entry)) do
                local current, default = Legacy(self, entry, key)
                if current ~= default then values[key] = default end
            end
        end
    end
    return values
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
    local frames, config = NS.HostBridge.FrameShapes(), Config(ID)
    for _, part in ipairs(frames.Parts()) do
        if not Shows(frames, part, PageArgs, config) then return true end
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
    return NS.HostBridge.FrameShapes().Set(nil, PageArgs(Config(ID)))
end

-- MSUF's All frames > Frame shape, through the host's own Open.
function Core:Open()
    return NS.HostBridge.OpenFrameShapeSettings()
end

-- MSUF's aura icons as one row, while the core offers them (Offered): the choice shapes.aurasShape steers every icon
-- type in one core Set (FollowCore). It shows the core's reading, own while that is not what the choice gives (a
-- shape set in MSUF's own menu), like an old shape setting turned on later.
local Auras = {}
Auras.__index = Auras
local auras = setmetatable({ id = "auras", label = "Aura icons (MSUF)", owner = ID, key = "aurasShape" }, Auras)

function Auras:IsOwn()
    local config = Config(ID)
    return config.aurasShape ~= LIKE or not Shows(NS.HostBridge.FrameShapes(), "auras", IconArgs, config)
end

-- "Other" for a shape of MSUF's own (circle, diamond, ...).
function Auras:OwnLabel()
    return LABELS[(NS.HostBridge.FrameShapes().Get("auras"))] or LABELS[AuraFamily(Config(ID))]
end

-- A pick of `value` (1-4) inside the caller's one undo step over every addon (the Shapes page, like MSUF's row):
-- the choice, then the icons in the shape it gives (FollowCore); the same choice again sets the icons back by itself
-- (MSUF's own menu moved them). false in combat or while the core does not offer the icons.
function Auras:Choose(value)
    local frames = NS.HostBridge.FrameShapes()
    if NS.InCombat() or not Offered(frames) then return false end
    if Config(ID).aurasShape ~= value then return NS.Suite.Set(ID, "aurasShape", value) end
    return frames.Set("auras", IconArgs(Config(ID)))
end

function Auras:Reset() return self:Choose(LIKE) end

-- The settings a pick writes (P.ShapePick): the choice; FollowCore sets the icons when it changes.
function Auras:Pick(value) return { aurasShape = value } end

-- Whether the core can open MSUF's Aura icons > Icon shape: version 2 brings FrameShapes.Open("auras"). Cold read.
function Auras:CanOpen()
    local frames = NS.HostBridge.FrameShapes()
    return Offered(frames) and (tonumber(frames.version) or 1) >= 2
end

function Auras:Open()
    return self:CanOpen() and NS.HostBridge.FrameShapes().Open("auras") == true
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

-- Every target in the page's order; MSUF's row after Buttons and switches on hosts that hand out frame shapes, its
-- aura icons' after it where the core offers them.
local lists = {}
function Shape.Targets()
    local frames = NS.HostBridge.FrameShapes()
    local kind = frames == nil and 0 or Offered(frames) and 2 or 1
    local list = lists[kind]
    if list then return list end
    list = {}
    for index, target in ipairs(Targets) do
        list[#list + 1] = target
        if kind > 0 and index == 2 then list[#list + 1] = core end
        if kind == 2 and index == 2 then list[#list + 1] = auras end
    end
    lists[kind] = list
    return list
end
