local root = assert(arg[1], "repository root required")
-- STYLE > Shapes on the real controller (MSUF_Suite/Core/Catalog/Shapes.lua, Core/Shape.lua): a target follows
-- the global shape while it is Like everything and keeps its own choice otherwise; each apply of a module with
-- shape settings bumps the generation once when a shape setting changed, a pass once, and a warm read reads no
-- settings; a target is own while its choice or a legacy shape setting is not the default, and Reset brings all of
-- them back; a global family change refreshes the active consumers of the targets that follow it (once each) and
-- MSUF's parts that drew the old shape (all of them in one core Set), a size change every target that is not
-- square, a lean change every slanted one, a target's own change only that target, and a pass over every module (login, profile, undo) none, while
-- each module of the pass reads the profile it applies; the skin holds the new windows' and controls' shapes before
-- the first module applies after an edit, an undo or a profile switch, and a windows or controls choice applies the
-- modules that paint Suite windows and controls once; a look's own control shape is no own shape of the buttons.
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end
UnitAffectingCombat = function() return false end
securecallfunction = function(callback, ...) return callback(...) end
local NS = Support.Load(root, "MSUF_Suite", {}, "Core/Suite.lua")
local S, Shape = NS.Suite, assert(NS.Shape, "Core/Shape.lua is not in the TOC")
NS.DB = { suite = { schema = 1, modules = {} } }

-- The skin engine and MSUF's frame shapes the integrations hand out in the client.
local pushes, engine, lookControl, skinHas = {}, nil, "round", nil
engine = { DB = { geometry = { roundWindows = false, controlShape = "round" } },
    Defaults = { geometry = { roundWindows = false, controlShape = "round" } },
    Geometry = { LookControlShape = function() return lookControl end },
    Theme = { SetWindowRounding = function(key, value) engine.DB.geometry[key] = value == true return true end,
        SetGeometry = function(key, value) engine.DB.geometry[key] = value return true end } }
local loaded, windowsOn = engine, true
-- Like MapkoSkin.lua's, ApplySuiteShapes ignores a repeat; the window and control getters name what they hand out.
NS.Skin = { LoadedEngine = function() return loaded end, WindowsEnabled = function() return windowsOn end,
    GetRoundedWindowGeometry = function() return "round all windows" end,
    GetWindowShape = function(family, size, lean)
        return family ~= "square" and table.concat({ family, size, lean }, " ") or nil
    end,
    GetOwnedControlGeometry = function(height, family, lean) return table.concat({ height, family, lean }, " ") end }
function NS.Skin.ApplySuiteShapes(windows, controls, size, lean)
    local shapes = table.concat({ windows, controls, size, lean }, " ")
    if shapes == skinHas then return end
    skinHas = shapes
    pushes[#pushes + 1] = shapes
end
local opened
NS.Menu = { Open = function(page) opened = page return true end }
local parts = { unitFrames = { "rounded", 2 }, castbars = { "square" } }
local sets = {}
local frames = {
    Parts = function() return { "unitFrames", "castbars" } end,
    Get = function(part) return parts[part][1], parts[part][2], parts[part][3] end,
    Set = function(part, family, size, lean)
        sets[#sets + 1] = table.concat({ tostring(part), family, tostring(size), tostring(lean) }, " ")
        return true
    end,
}
local host = frames
NS.HostBridge = { FrameShapes = function() return host end }
NS.MinimizedWindows = { Refresh = function() end }

-- Every apply in order while recording; the real apply runs (not started: no module runtime loads).
local apply, applied, recording = S.Apply, {}, false
S.Apply = function(id, catalogPass)
    if recording then applied[#applied + 1] = id end
    return apply(id, catalogPass)
end
local function Record(fn)
    applied, sets, pushes, recording = {}, {}, {}, true
    fn()
    recording = false
    table.sort(applied)
    return table.concat(applied, " ")
end
local function Set(id, key, value) assert(S.Set(id, key, value), id .. "." .. key) end

------------------------------------------------------------------ resolver
S.ApplyAll()
assert(select("#", Shape.Global()) == 3, "Global returns family, size and lean")
local family, size, lean = Shape.Global()
assert(family == "square" and size == 2 and lean == 1, "Square, Medium, lean 1 are the defaults (today's look)")
assert(Shape.Family("damageMeter") == "square" and Shape.Family("windows") == "square", "everything starts square")
local before = Shape.Revision()
Set("shapes", "family", 2)
assert(Shape.Revision() == before + 1, "one settings change bumps the generation once")
assert(Shape.Family("damageMeter") == "rounded" and Shape.Family("chat") == "rounded", "Like everything follows")
Set("damageMeter", "uiShape", 4)
assert(Shape.Family("damageMeter") == "slanted" and Shape.Family("bags") == "rounded", "an own choice wins for its target only")
assert(Shape.Size("damageMeter") == 2 and Shape.Lean("damageMeter") == 1, "size and lean are the page's")
before = Shape.Revision()
Set("chat", "panelRound", true)
assert(Shape.Revision() == before, "a module without a shape choice leaves the generation")
local config, reads = S.Config, 0
S.Config = function(id) reads = reads + 1 return config(id) end
for _ = 1, 50 do Shape.Family("damageMeter") Shape.Global() Shape.Size("chat") end
S.Config = config
assert(reads == 0, "a warm read reads no settings: " .. reads)

------------------------------------------------------------------ own and reset over legacy shape settings
local function Target(id) return Shape.Target(id) end
assert(Target("cooldownManager").legacy[1].keys == nil, "legacy patterns resolve at their first read, not at load")
for _, target in ipairs(NS.ShapeTargets) do
    target:OwnLabel()
    for _, entry in ipairs(target.legacy) do
        assert(entry.keys and #entry.keys > 0, target.id .. " legacy pattern matches nothing: " .. entry[1])
    end
end
assert(Target("chat"):IsOwn() and Target("chat"):OwnLabel() == "Rounded", "a rounded chat panel is chat's own shape")
Set("minimap", "shape", 2)
assert(Target("minimap"):IsOwn() and Target("minimap"):OwnLabel() == "Circle", "a choice shows its own label")
Set("cooldownManager", "ess_iconShape", 3)
Set("cooldownManager", "buf_iconShape", 2)
assert(#Target("cooldownManager").legacy[1].keys == 12, "every cooldown view's icon shape is a legacy key")
assert(Target("cooldownManager"):OwnLabel() == "Mixed", "two views with two shapes are Mixed")
local zoom = S.Config("minimap").zoom
for _, id in ipairs({ "chat", "minimap", "cooldownManager", "damageMeter" }) do
    assert(Target(id):Reset(), id .. " reset")
    assert(not Target(id):IsOwn(), id .. " follows the page after Reset")
end
local cdm = S.Config("cooldownManager")
assert(S.Config("chat").panelRound == false and S.Config("minimap").shape == 1, "legacy keys are back at their default")
assert(cdm.ess_iconShape == 1 and cdm.buf_iconShape == 1 and S.Config("damageMeter").uiShape == 1, "every key reset")
assert(S.Config("minimap").zoom == zoom, "Reset leaves the other settings")
-- A legacy entry of another module than the owner: Own and Reset reach that module's keys, one ResetKeys each.
local combat, resetKeys, resets = Target("combat"), S.ResetKeys, {}
combat.legacy[#combat.legacy + 1] = { "^iconShape$", module = "buffReminders" }
assert(not combat:IsOwn(), "another module's default keeps the target following")
Set("buffReminders", "iconShape", 2)
assert(combat:IsOwn() and combat:OwnLabel() == "Circle", "another module's legacy key is the target's own")
Set("castEnhancements", "uiShape", 3)
assert(combat:OwnLabel() == "Mixed", "the owner's choice and the other module's key are Mixed")
S.ResetKeys = function(id, values)
    resets[#resets + 1] = id
    return resetKeys(id, values)
end
assert(combat:Reset(), "combat reset")
S.ResetKeys = resetKeys
table.sort(resets)
assert(table.concat(resets, " ") == "battleRes buffReminders castEnhancements",
    "one ResetKeys per module: " .. table.concat(resets, " "))
assert(S.Config("buffReminders").iconShape == 1 and S.Config("castEnhancements").uiShape == 1 and not combat:IsOwn(),
    "Reset brings the other module's key and the owner's choice back")
combat.legacy[#combat.legacy] = nil
-- A battle res card the user sized, moved, thickened or textured keeps today's square art (BattleRes.lua): the
-- combat helpers show it as their own Square, and Reset brings that setting back.
local ownCard = { backgroundWidth = 120, backgroundHeight = 40, backgroundX = 4, backgroundY = -4, borderWidth = 120,
    borderHeight = 40, borderX = 2, borderY = -2, borderThickness = 3, borderTexture = "Interface\\Buttons\\WHITE8X8" }
for key, value in pairs(ownCard) do
    Set("battleRes", key, value)
    assert(combat:IsOwn() and combat:OwnLabel() == "Square", "battle res " .. key .. " is not the combat helpers' own")
    assert(combat:Reset() and S.Config("battleRes")[key] ~= value and not combat:IsOwn(), "Reset kept battle res " .. key)
end
assert(Target("bags"):OwnLabel() == "Rounded", "a target that follows shows the page's shape")
engine.DB.geometry.roundWindows = true
assert(Target("windows"):IsOwn() and Target("windows"):OwnLabel() == "Rounded", "round windows are the windows' own")
loaded = nil
assert(not Target("windows"):IsOwn(), "a skin that is not loaded keeps nothing own")
loaded = engine
assert(Target("windows"):Reset() and engine.DB.geometry.roundWindows == false, "Reset turns round windows off in the skin")
lookControl, engine.DB.geometry.controlShape = "pill", "pill"
assert(not Target("controls"):IsOwn(), "a look's own control shape is no own shape of the buttons")
engine.DB.geometry.controlShape = "continuous"
assert(Target("controls"):IsOwn() and Target("controls"):OwnLabel() == "Rounded", "a control shape off the look's is own")
assert(Target("controls"):Reset() and engine.DB.geometry.controlShape == "pill", "Reset brings the look's control shape back")
lookControl, engine.DB.geometry.controlShape = "round", "round"

------------------------------------------------------------------ window-type targets (lead decision D-W1)
local Art, bags = NS.ShapeArt, Target("bags")
Set("shapes", "family", 1)
assert(Art.WindowFor("bags") == nil and Art.ControlFor("bags", 20) == "20 square 1", "square bags paint today's art")
engine.DB.geometry.roundWindows = true
assert(Art.WindowFor("bags") == "round all windows" and bags:IsOwn() and bags:OwnLabel() == "Rounded",
    "Like everything keeps the Skin's Round all windows, shown as the bags' own")
assert(Art.ControlFor("bags", 20) == "20 square 1", "Round all windows never shapes controls")
-- The Shapes page's Own chip opens Skinning for it (Shapes.lua Follow); Reset refuses and the Skin's switch stays.
assert(Shape.RoundedBySkin("bags") and not Shape.RoundedBySkin("frames"), "the bags are rounded by the Skin")
assert(not bags:Reset() and opened == nil and engine.DB.geometry.roundWindows, "Reset refused, the Skin's global "
    .. "switch stays")
windowsOn = false
assert(Art.WindowFor("bags") == nil and not bags:IsOwn(), "Skin Suite windows off: no Round all windows")
windowsOn = true
Set("bags", "uiShape", 4)
assert(Art.WindowFor("bags") == "slanted 2 1" and Art.ControlFor("bags", 20) == "20 slanted 1"
    and bags:OwnLabel() == "Slanted", "an own shape wins over Round all windows")
reads = 0
S.Config = function(id) reads = reads + 1 return config(id) end
for _ = 1, 50 do Art.WindowFor("bags") Art.ControlFor("bags", 20) end
S.Config = config
assert(reads == 0, "a warm window or control read reads no settings: " .. reads)
assert(bags:Reset() and bags:IsOwn() and Art.WindowFor("bags") == "round all windows", "Reset of an own shape keeps "
    .. "Round all windows")
engine.DB.geometry.roundWindows = false
assert(not bags:IsOwn() and Art.WindowFor("bags") == nil, "Round all windows off: the bags follow the page")
Set("shapes", "family", 2)
assert(Art.WindowFor("bags") == "rounded 2 1" and Art.ControlFor("bags", 20) == "20 rounded 1", "and its family")

------------------------------------------------------------------ routing
for _, id in ipairs({ "damageMeter", "chat", "chatMessenger", "minimap" }) do S.states[id].active = true end
S.states.bags.active = false
Set("damageMeter", "uiShape", 3)
assert(Shape.MovesCore({ family = true }) and not Shape.MovesCore({ windowsShape = true }), "only a family, size or "
    .. "lean write moves MSUF's frames (the menu's undo step over every addon)")
local reached = Record(function() Set("shapes", "family", 3) end)
assert(reached == "chat chatMessenger minimap shapes", "a global change reaches the active followers only: " .. reached)
assert(#pushes == 1 and pushes[1] == "slanted slanted 2 1", "the skin takes the new shape once: " .. table.concat(pushes, ", "))
assert(#sets == 1 and sets[1] == "unitFrames slanted 2 1", "MSUF's parts that drew the old shape follow: " .. table.concat(sets, ", "))
reached = Record(function() Set("damageMeter", "uiShape", 1) end)
assert(reached == "damageMeter" and #pushes == 0 and #sets == 0, "an own choice refreshes its module only: " .. reached)
reached = Record(function() Set("shapes", "windowsShape", 2) end)
assert(reached == "chat shapes" and pushes[1] == "square slanted 2 1", "the windows' own shape reaches the skin and the "
    .. "active window painters: " .. reached)
assert(not Shape.MovesCore({ family = true }), "no MSUF part draws the page's shape: a write moves none")
parts.unitFrames, parts.castbars = { "slanted", nil, 1 }, { "slanted", nil, 1 }
assert(Shape.MovesCore({ lean = true }), "a part that draws the page's shape moves with a lean write")
Record(function() Set("shapes", "lean", 2) end)
assert(#sets == 1 and sets[1] == "nil slanted 2 2", "every part drew the old shape: one core Set for all: "
    .. table.concat(sets, ", "))
Set("shapes", "lean", 1)
parts.unitFrames, parts.castbars = { "rounded", 2 }, { "square" }
S.Config("shapes").family = 1
Record(function() S.ApplyAll() end)
assert(#sets == 0 and Shape.Family("damageMeter") == "square", "a pass routes nothing to MSUF and reads fresh")
assert(#pushes == 1 and pushes[1] == "square square 2 1", "a pass hands the skin the shapes it restored")
assert(Record(function() Set("shapes", "size", 3) end) == "shapes", "size alone reaches no square target")
Set("damageMeter", "uiShape", 3)
reached = Record(function() Set("shapes", "size", 1) end)
assert(reached == "damageMeter shapes", "a size change reaches an own Rounded target under a square page: " .. reached)
Set("damageMeter", "uiShape", 1)
Set("shapes", "family", 3)
reached = Record(function() Set("shapes", "size", 3) end)
assert(reached == "chat chatMessenger damageMeter minimap shapes", "a size change reaches every slanted target: " .. reached)
reached = Record(function() Set("shapes", "lean", 2) end)
assert(reached == "chat chatMessenger damageMeter minimap shapes", "a lean change reaches every slanted target: " .. reached)
Set("damageMeter", "uiShape", 2)
reached = Record(function() Set("shapes", "lean", 1) end)
assert(reached == "chat chatMessenger minimap shapes", "a lean change leaves a square target: " .. reached)
Set("damageMeter", "uiShape", 1)

------------------------------------------------------------------ the generation as a change token, passes
before = Shape.Revision()
Set("damageMeter", "autoCurrent", not S.Config("damageMeter").autoCurrent)
S.Apply("shapes")
assert(Shape.Revision() == before, "an apply without a shape change keeps the generation")
S.ApplyAll()
assert(Shape.Revision() == before + 1, "a pass bumps the generation once")
Set("shapes", "family", 2)
assert(Shape.Family("minimap") == "rounded" and Shape.Family("actionbars") == "rounded", "profile A is rounded")
local profile, during, spy = NS.DB.suite.modules, {}, S.Apply
NS.DB.suite.modules = {}
S.Apply = function(id, catalogPass)
    if id == "minimap" or id == "actionbars" then during[#during + 1] = Shape.Family(id) end
    return spy(id, catalogPass)
end
S.ApplyAll()
S.Apply = spy
assert(table.concat(during, " ") == "square square", "a profile switch reads the new profile: " .. table.concat(during, " "))
NS.DB.suite.modules = profile
S.ApplyAll()
Set("shapes", "family", 1)

------------------------------------------------------------------ the skin first
local painters = { "actionbars", "bags", "characterPanel", "groupFinderTools", "keystoneReadyCheck" }
for _, id in ipairs(painters) do S.states[id].active = true end
reached = Record(function() Set("shapes", "windowsShape", 3) end)
-- Window-type modules (Bags, Character panel) draw their own target's shape (D-W1): a windows or controls choice
-- leaves them. The Group finder stays a windows painter: following the page with Square, its frame takes the
-- Skin's Suite window shape (GroupFinderTools.lua Shape).
assert(reached == "actionbars chat groupFinderTools keystoneReadyCheck shapes",
    "a windows choice applies each window painter once: " .. reached)
reached = Record(function() Set("shapes", "controlsShape", 4) end)
assert(reached == "keystoneReadyCheck shapes", "a controls choice applies each control painter once: " .. reached)
Set("shapes", "windowsShape", 1)
Set("shapes", "controlsShape", 1)
Set("shapes", "size", 2)
-- Each module that applies finds the skin holding the shapes it paints with.
local held, inner = {}, S.Apply
S.Apply = function(id, catalogPass)
    if id ~= "shapes" then held[#held + 1] = skinHas end
    return inner(id, catalogPass)
end
local function SkinFirst(fn, want, what)
    held = {}
    fn()
    assert(#held > 0 and skinHas == want, what .. " left the skin at " .. tostring(skinHas))
    for _, shapes in ipairs(held) do assert(shapes == want, what .. ": a module applied while the skin had " .. shapes) end
end
SkinFirst(function() Set("shapes", "family", 2) end, "rounded rounded 2 1", "an edit")
SkinFirst(function()
    S.Config("shapes").family = 3
    S.ApplyAll()
end, "slanted slanted 2 1", "an undo")
SkinFirst(function()
    NS.DB.suite.modules = {}
    S.ApplyAll()
end, "square square 2 1", "a profile switch")
NS.DB.suite.modules = profile
S.Apply = inner
S.ApplyAll()
Set("shapes", "family", 1)
for _, id in ipairs(painters) do S.states[id].active = false end

------------------------------------------------------------------ MSUF's row, old and new hosts
local list = Shape.Targets()
assert(list[3].id == "frames" and #list == #NS.ShapeTargets + 1, "MSUF's row follows Buttons and switches")
parts.unitFrames = { "square" }
assert(not list[3]:IsOwn() and list[3]:OwnLabel() == "Square", "MSUF's frames follow the page")
parts.castbars = { "slanted", nil, 2 }
assert(list[3]:IsOwn() and list[3]:OwnLabel() == "Mixed", "a part with its own shape makes MSUF's row own")
sets = {}
InCombatLockdown = function() return true end
assert(not S.Set("shapes", "family", 2) and not list[3]:Reset() and #sets == 0, "nothing sets MSUF's parts in combat")
InCombatLockdown = function() return false end
assert(list[3]:Reset() and sets[1] == "nil square 2 1", "Reset sets every part to the page's shape")
host = nil
list = Shape.Targets()
assert(#list == #NS.ShapeTargets and list[3].id ~= "frames", "an older host lists no MSUF row")
print(("shapes: %d targets, resolver, own and reset, routing ok"):format(#NS.ShapeTargets))
