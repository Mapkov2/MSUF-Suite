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
-- Like MapkoSkin.lua's, ApplySuiteShapes ignores a repeat (an own family is marked !); the window and control getters
-- name what they hand out.
NS.Skin = { LoadedEngine = function() return loaded end, WindowsEnabled = function() return windowsOn end,
    GetRoundedWindowGeometry = function() return "round all windows" end,
    GetWindowShape = function(family, size, lean)
        return family ~= "square" and table.concat({ family, size, lean }, " ") or nil
    end,
    GetOwnedControlGeometry = function(height, family, lean) return table.concat({ height, family, lean }, " ") end }
local controlRoundness
function NS.Skin.ApplySuiteShapes(windows, controls, size, lean, ownWindows, ownControls, roundness)
    controlRoundness = roundness
    local shapes = table.concat({ tostring(windows) .. (ownWindows and "!" or ""),
        tostring(controls) .. (ownControls and "!" or ""), size, lean }, " ")
    if shapes == skinHas then return end
    skinHas = shapes
    pushes[#pushes + 1] = shapes
end
local opened
NS.Menu = { Open = function(page) opened = page return true end }
local parts = { unitFrames = { "rounded", 2, nil, 3 }, castbars = { "square" } }
local aurasState = { "square", nil, nil, nil }
local hostAuras, hostVersion, openedPart = true, 2, nil
local sets = {}
local frames = {
    version = 2,
    Parts = function() return { "unitFrames", "castbars" } end,
    Label = function(part)
        if part == "unitFrames" then return "Unit frames" end
        if part == "castbars" then return "Castbars" end
        if part == "auras" and hostAuras then return "Aura icons" end
    end,
    Get = function(part)
        if part == "auras" then return aurasState[1], aurasState[2], aurasState[3], aurasState[4] end
        return parts[part][1], parts[part][2], parts[part][3], parts[part][4]
    end,
    Set = function(part, family, size, lean, strength)
        sets[#sets + 1] = table.concat({ tostring(part), family, tostring(size), tostring(lean),
            tostring(strength) }, " ")
        if part == "auras" then
            aurasState = { family, nil, lean, strength }
        end
        return true
    end,
    Open = function(part)
        openedPart = part
        return true
    end,
}
local host = frames
NS.HostBridge = { FrameShapes = function() return host end,
    OpenFrameShapeSettings = function() openedPart = "frames" return true end }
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

-- A cut-short login can paint a window before the settings-only Shapes
-- module at the end of the catalog is visited. Its first edit still routes.
do
    local panel = S.Config("characterPanel")
    local saved = panel.uiShape
    panel.uiShape = 3
    S.states.characterPanel.active = true
    Shape.Pass()
    local routed = Record(function() Set("shapes", "roundness", 1) end)
    assert(routed == "characterPanel shapes", "first strength edit missed an open panel: " .. routed)
    assert(Shape.Size("character") == 1, "wrong first strength")
    panel.uiShape = saved
    S.states.characterPanel.active = false
    S.Config("shapes").roundness = 3
end

-- Only the active painter of Blizzard's two rows receives global rounding.
do
    local config = S.Config("shapes")
    local family, strength = config.family, config.roundness
    S.states.playerAuraSkins.active = true
    Set("shapes", "family", 1)
    assert(Record(function() Set("shapes", "family", 2) end) == "playerAuraSkins shapes")
    S.states.playerAuras.active = true
    assert(Record(function() Set("shapes", "roundness", 4) end) == "playerAuras shapes")
    assert(Record(function() Set("shapes", "family", 3) end) == "playerAuras shapes")
    local lean = config.lean
    assert(Record(function() Set("shapes", "lean", 3 - lean) end) == "playerAuras shapes")
    Set("shapes", "lean", lean)
    assert(Record(function() Set("shapes", "family", 1) end) == "playerAuras shapes")
    S.states.playerAuraSkins.active, S.states.playerAuras.active = false, false
    Set("shapes", "roundness", strength)
    if family ~= 1 then Set("shapes", "family", family) end
end

------------------------------------------------------------------ resolver
S.ApplyAll()
assert(select("#", Shape.Global()) == 3, "Global returns family, size and lean")
local family, size, lean = Shape.Global()
assert(family == "square" and size == 3 and lean == 1, "Square, Medium, lean 1 are the defaults (today's look)")
assert(Shape.Strength("rounded") == 3 and Shape.Strength("slanted") == 3, "strength defaults are 3")
assert(Shape.Family("damageMeter") == "square" and Shape.Family("windows") == "square", "everything starts square")
local before = Shape.Revision()
Set("shapes", "family", 2)
assert(Shape.Revision() == before + 1, "one settings change bumps the generation once")
assert(Shape.Family("damageMeter") == "rounded" and Shape.Family("chat") == "rounded", "Like everything follows")
Set("damageMeter", "uiShape", 4)
assert(Shape.Family("damageMeter") == "slanted" and Shape.Family("bags") == "rounded", "an own choice wins for its target only")
assert(Shape.Size("damageMeter") == 3 and Shape.Lean("damageMeter") == 1, "strength and lean are the page's")
Set("shapes", "slant", 5)
assert(Shape.Size("damageMeter") == 5 and Shape.Size("bags") == 3, "own slanted takes slant strength, rounded keeps roundness")
Set("shapes", "slant", 3)
assert(Shape.Draws("rounded") and Shape.Draws("slanted") and not Shape.Draws("square"), "Draws reflects drawn families")
before = Shape.Revision()
Set("chat", "panelRound", true)
assert(Shape.Revision() == before, "a module without a shape choice leaves the generation")
local config, reads = S.Config, 0
S.Config = function(id) reads = reads + 1 return config(id) end
for _ = 1, 50 do Shape.Family("damageMeter") Shape.Global() Shape.Size("chat") Shape.Draws("slanted") end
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
-- A pick (a Shape row chip, the Shapes page's dropdown) writes the choice and the owner's old shape settings that keep
-- a shape back at their defaults: Slanted over an old Rounded health bar turns it off; a cut direction only steers and
-- stays. The Skin's settings and another module's stay: an explicit choice wins over them.
local plates = Target("nameplates")
local roundedKey, directionKey = plates.legacy[1].keys[1], plates.legacy[3].keys[1]
Set("nameplates", roundedKey, true)
Set("nameplates", directionKey, 3)
local pick, count = plates:Pick(4), 0
for _ in pairs(pick) do count = count + 1 end
assert(count == 2 and pick.uiShape == 4 and pick[roundedKey] == false, "Slanted does not turn the old Rounded off")
assert(Target("minimap"):Pick(3).shape == nil, "a pick writes an old setting already at its default")
Set("minimap", "shape", 2)
assert(Target("minimap"):Pick(3).shape == 1, "a family does not set the map Square again")
Set("battleRes", "borderThickness", 3)
assert(combat:Pick(3).borderThickness == nil, "a pick reset another module's setting (a battle res card)")
engine.DB.geometry.roundWindows = true
local windowsPick = Target("windows"):Pick(2)
assert(windowsPick.windowsShape == 2 and windowsPick.roundWindows == nil, "a pick wrote the Skin's Round all windows")
Set("shapes", "windowsShape", 2)
assert(Target("windows"):OwnLabel() == "Square", "an own Square shows Square while Round all windows is on")
for _, id in ipairs({ "nameplates", "minimap", "combat", "windows" }) do assert(Target(id):Reset(), id .. " reset") end
assert(not engine.DB.geometry.roundWindows and S.Config("battleRes").borderThickness ~= 3, "the resets left a shape")

------------------------------------------------------------------ window-type targets (lead decision D-W1)
local Art, bags = NS.ShapeArt, Target("bags")
Set("shapes", "family", 1)
assert(Art.WindowFor("bags") == nil and Art.ControlFor("bags", 20) == "20 square 1", "square bags paint today's art")
engine.DB.geometry.roundWindows = true
assert(Art.WindowFor("bags") == "round all windows" and bags:IsOwn() and bags:OwnLabel() == "Rounded",
    "Like everything keeps the Skin's Round all windows, shown as the bags' own")
assert(Art.ControlFor("bags", 20) == "20 square 1", "Round all windows never shapes controls")
-- The Shapes page's Like everything says so (Shapes.lua); Reset refuses and the Skin's switch stays.
assert(Shape.RoundedBySkin("bags") and not Shape.RoundedBySkin("frames"), "the bags are rounded by the Skin")
assert(not bags:Reset() and opened == nil and engine.DB.geometry.roundWindows, "Reset refused, the Skin's global "
    .. "switch stays")
windowsOn = false
assert(Art.WindowFor("bags") == nil and not bags:IsOwn(), "Skin Suite windows off: no Round all windows")
windowsOn = true
Set("bags", "uiShape", 4)
assert(Art.WindowFor("bags") == "slanted 3 1" and Art.ControlFor("bags", 20) == "20 slanted 1"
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
assert(Art.WindowFor("bags") == "rounded 3 1" and Art.ControlFor("bags", 20) == "20 rounded 1", "and its family")
-- An own Square under a rounded page: plain square art for the bags; "square" for the skin, no corner. A Square
-- the windows and controls only follow stays nil, today's look.
Set("bags", "uiShape", 2)
assert(Art.WindowFor("bags") == nil and Art.ControlFor("bags", 20) == nil, "the bags' own Square kept a Skin corner")
Set("bags", "uiShape", 1)
Set("shapes", "windowsShape", 2)
Set("shapes", "controlsShape", 2)
assert(skinHas == "square! square! 3 1", "an own Square under a rounded page did not reach the skin: " .. skinHas)
Set("shapes", "windowsShape", 1)
Set("shapes", "controlsShape", 1)
Set("shapes", "family", 1)
assert(skinHas == "nil nil 3 1", "a Square the windows follow is not today's look: " .. skinHas)
Set("shapes", "family", 2)
-- The windows' own Square wins over the Skin's Round all windows (its switch stays): the bags follow the page then.
engine.DB.geometry.roundWindows = true
Set("shapes", "windowsShape", 2)
assert(not Shape.RoundsAllWindows() and not Shape.RoundedBySkin("bags") and Art.WindowFor("bags") == "rounded 3 1"
    and engine.DB.geometry.roundWindows, "Round all windows won over the windows' own Square")
Set("shapes", "windowsShape", 4)
assert(not Shape.RoundsAllWindows() and Art.WindowFor("bags") == "rounded 3 1", "Round all windows won over the "
    .. "windows' own Slanted")
Set("shapes", "roundness", 5)
assert(controlRoundness == 5 and Shape.Size("windows") == 3, "slanted windows swallowed the controls' Roundness")
Set("shapes", "roundness", 3)
Set("shapes", "windowsShape", 1)
assert(Shape.RoundsAllWindows() and Art.WindowFor("bags") == "round all windows", "Like everything lost Round all windows")
engine.DB.geometry.roundWindows = false

------------------------------------------------------------------ routing
for _, id in ipairs({ "damageMeter", "chat", "chatMessenger", "minimap" }) do S.states[id].active = true end
S.states.bags.active = false
Set("damageMeter", "uiShape", 3)
assert(Shape.MovesCore({ family = true }) and Shape.MovesCore({ roundness = true })
    and Shape.MovesCore({ aurasShape = true }) and not Shape.MovesCore({ windowsShape = true }),
    "only a family, strength, lean or auras write moves MSUF's frames or aura icons")
local reached = Record(function() Set("shapes", "family", 3) end)
assert(reached == "chat chatMessenger minimap shapes", "a global change reaches the active followers only: " .. reached)
assert(#pushes == 1 and pushes[1] == "slanted slanted 3 1", "the skin takes the new shape once: " .. table.concat(pushes, ", "))
assert(#sets == 2 and sets[1] == "unitFrames slanted nil 1 3" and sets[2] == "auras slanted nil 1 3",
    "MSUF's parts and auras that drew the old shape follow: " .. table.concat(sets, ", "))
reached = Record(function() Set("damageMeter", "uiShape", 1) end)
assert(reached == "damageMeter" and #pushes == 0 and #sets == 0, "an own choice refreshes its module only: " .. reached)
reached = Record(function() Set("shapes", "windowsShape", 2) end)
assert(reached == "chat shapes" and pushes[1] == "square! slanted 3 1", "the windows' own shape reaches the skin and the "
    .. "active window painters: " .. reached)
aurasState = { "own" }
assert(not Shape.MovesCore({ family = true }), "no MSUF part draws the page's shape: a write moves none")
parts.unitFrames, parts.castbars = { "slanted", nil, 1, 3 }, { "slanted", nil, 1, 3 }
assert(Shape.MovesCore({ lean = true }) and Shape.MovesCore({ slant = true }), "a part that draws the page's shape moves with lean/slant")
Record(function() Set("shapes", "lean", 2) end)
assert(#sets == 1 and sets[1] == "nil slanted nil 2 3", "every part drew the old shape: one core Set for all: "
    .. table.concat(sets, ", "))
Set("shapes", "lean", 1)
parts.unitFrames, parts.castbars = { "rounded", 2, nil, 3 }, { "square" }
aurasState = { "square" }
S.Config("shapes").family = 1
Record(function() S.ApplyAll() end)
assert(#sets == 0 and Shape.Family("damageMeter") == "square", "a pass routes nothing to MSUF and reads fresh")
assert(#pushes == 1 and pushes[1] == "square! nil 3 1", "a pass hands the skin the shapes it restored")
assert(Record(function() Set("shapes", "roundness", 5) end) == "shapes", "roundness alone reaches no square target")
Set("damageMeter", "uiShape", 3)
reached = Record(function() Set("shapes", "roundness", 1) end)
assert(reached == "damageMeter shapes", "a roundness change reaches an own Rounded target under a square page: " .. reached)
Set("damageMeter", "uiShape", 1)
Set("shapes", "family", 3)
reached = Record(function() Set("shapes", "roundness", 4) end)
assert(reached == "shapes", "a roundness change leaves slanted targets: " .. reached)
reached = Record(function() Set("shapes", "slant", 5) end)
assert(reached == "chat chatMessenger damageMeter minimap shapes", "a slant change reaches every slanted target: " .. reached)
reached = Record(function() Set("shapes", "lean", 2) end)
assert(reached == "chat chatMessenger damageMeter minimap shapes", "a lean change reaches every slanted target: " .. reached)
Set("damageMeter", "uiShape", 2)
reached = Record(function() Set("shapes", "lean", 1) end)
assert(reached == "chat chatMessenger minimap shapes", "a lean change leaves a square target: " .. reached)
Set("damageMeter", "uiShape", 1)
Set("shapes", "family", 2)
Set("chat", "inputShape", 4)
assert(Shape.Draws("slanted"), "a slanted chat inputShape does not report Draws('slanted')")
reached = Record(function() Set("shapes", "lean", 2) end)
assert(reached == "chat chatMessenger shapes", "a lean change does not reach a slanted chat inputShape: " .. reached)
Set("chat", "inputShape", 1)
assert(not Shape.Draws("slanted"), "Follow chat kept Draws('slanted') active")
Set("shapes", "lean", 1)
Set("shapes", "family", 3)
Set("shapes", "roundness", 3)
Set("shapes", "slant", 3)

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
assert(skinHas == "rounded! slanted! 3 1", "own Rounded windows and Slanted controls did not reach the skin as own: "
    .. skinHas)
-- Under Round all windows an own windows shape coming or going also reaches the window-type modules that follow the
-- page (Shape.RoundsAllWindows); one own shape for another does not.
engine.DB.geometry.roundWindows = true
local windowPainters = "actionbars chat groupFinderTools keystoneReadyCheck shapes"
reached = Record(function() Set("shapes", "windowsShape", 2) end)
assert(reached == windowPainters, "one own windows shape for another reached the window modules: " .. reached)
reached = Record(function() Set("shapes", "windowsShape", 1) end)
assert(reached == "actionbars bags characterPanel chat groupFinderTools keystoneReadyCheck shapes" and Shape.RoundsAllWindows(),
    "Like everything again did not reach the window modules: " .. reached)
reached = Record(function() Set("shapes", "windowsShape", 3) end)
assert(reached == "actionbars bags characterPanel chat groupFinderTools keystoneReadyCheck shapes"
    and not Shape.RoundsAllWindows(), "an own windows shape did not reach the window modules: " .. reached)
engine.DB.geometry.roundWindows = false
reached = Record(function() Set("shapes", "windowsShape", 1) end)
assert(reached == windowPainters, "without Round all windows the window modules were applied: " .. reached)
Set("shapes", "controlsShape", 1)
Set("shapes", "roundness", 3)
Set("shapes", "slant", 3)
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
SkinFirst(function() Set("shapes", "family", 2) end, "rounded rounded 3 1", "an edit")
SkinFirst(function()
    S.Config("shapes").family = 3
    S.ApplyAll()
end, "slanted slanted 3 1", "an undo")
SkinFirst(function()
    NS.DB.suite.modules = {}
    S.ApplyAll()
end, "nil nil 3 1", "a profile switch")
NS.DB.suite.modules = profile
S.Apply = inner
S.ApplyAll()
Set("shapes", "family", 1)
for _, id in ipairs(painters) do S.states[id].active = false end

------------------------------------------------------------------ MSUF's rows, old and new hosts
local list = Shape.Targets()
assert(list[3].id == "frames" and list[4].id == "auras" and #list == #NS.ShapeTargets + 2,
    "MSUF's rows follow Buttons and switches")
parts.unitFrames = { "square" }
assert(not list[3]:IsOwn() and list[3]:OwnLabel() == "Square", "MSUF's frames follow the page")
parts.castbars = { "slanted", nil, 2, 3 }
assert(list[3]:IsOwn() and list[3]:OwnLabel() == "Mixed", "a part with its own shape makes MSUF's row own")
sets = {}
InCombatLockdown = function() return true end
assert(not S.Set("shapes", "family", 2) and not list[3]:Reset() and not list[4]:Choose(3) and #sets == 0,
    "nothing sets MSUF's parts or auras in combat")
InCombatLockdown = function() return false end
assert(list[3]:Reset() and sets[1] == "nil square nil nil nil", "Reset sets every part to the page's shape")
local coreF, coreS, coreL, coreT = Shape.CoreArgs("rounded")
assert(coreF == "rounded" and coreS == 2 and coreL == nil and coreT == 3, "CoreArgs rounded step 3")
-- Auras row: shown, own, mixed, Choose = one write (also re-sets when unchanged), follows page, keeps own, CanOpen/Open.
local aurasRow = list[4]
aurasState = { "square" }
assert(not aurasRow:IsOwn() and aurasRow:OwnLabel() == "Square", "auras starts square following page")
aurasState = { "own" }
assert(aurasRow:IsOwn() and aurasRow:OwnLabel() == "Other", "MSUF own aura shape shows Other")
aurasState = { "mixed" }
assert(aurasRow:IsOwn() and aurasRow:OwnLabel() == "Mixed", "mixed aura shapes show Mixed")
sets = {}
assert(aurasRow:Choose(3) and #sets == 1 and sets[1] == "auras rounded nil nil 3", "Choose writes auras once")
aurasState = { "own" }
sets = {}
assert(aurasRow:Choose(3) and #sets == 1 and sets[1] == "auras rounded nil nil 3",
    "Choose re-sets icons even when choice is unchanged")
sets = {}
Record(function() Set("shapes", "family", 3) end)
assert(#sets == 0 or not sets[1]:find("^auras "), "page change did not overwrite an own aura shape")
assert(aurasRow:Choose(1) and aurasState[1] == "slanted", "Reset/Like everything follows the page")
aurasState = { "slanted", nil, 1, 3 }
Record(function() Set("shapes", "slant", 5) end)
assert(aurasState[4] == 5, "auras followed page slant strength change")
assert(aurasRow:CanOpen() and aurasRow:Open() and openedPart == "auras", "auras Open works on v2 host")
frames.version = 1
assert(not aurasRow:CanOpen() and not aurasRow:Open(), "auras CanOpen/Open false on v1 host")
frames.version = 2
hostAuras = false
list = Shape.Targets()
assert(#list == #NS.ShapeTargets + 1 and list[3].id == "frames" and list[4].id ~= "auras",
    "without Label(auras), no auras row is listed")
hostAuras = true
host = nil
list = Shape.Targets()
assert(#list == #NS.ShapeTargets and list[3].id ~= "frames", "an older host lists no MSUF row")

------------------------------------------------------------------ migration (old size -> roundness / slant)
-- Revision 47 is the last profile format before MigrateShapeStrengths.
local oldDB = { suite = { revision = 47, schema = 1,
    modules = { shapes = { family = 3, size = 1 } },
    moduleState = { shapes = { edited = { size = true } } } } }
S.Normalize(oldDB)
local migrated = oldDB.suite.modules.shapes
assert(migrated.roundness == 2 and migrated.slant == 1 and migrated.size == nil,
    "migration mapped size 1 to roundness 2, slant 1 and cleared size")
local edited = oldDB.suite.moduleState.shapes.edited
assert(edited.roundness == true and edited.slant == true and edited.size == nil,
    "migration moved edited.size to roundness and slant")
assert(oldDB.suite.revision == S.MigrationRevision, "the strength migration did not advance the profile revision")
migrated.roundness, migrated.slant = 4, 5
S.Normalize(oldDB)
local current = oldDB.suite.modules.shapes
assert(current.roundness == 4 and current.slant == 5 and current.size == nil,
    "normalizing a migrated profile replaced the edited strengths")
for _, revision in ipairs({ 48, S.MigrationRevision }) do
    local profile = { suite = { revision = revision, schema = 1,
        modules = { shapes = { family = 3, size = 1, roundness = 5, slant = 4 } } } }
    S.Normalize(profile)
    local shapes = profile.suite.modules.shapes
    assert(shapes.roundness == 5 and shapes.slant == 4,
        "revision " .. revision .. " reapplied a retired size over the selected strengths")
end
print(("shapes: %d targets, resolver, own and reset, routing, auras, migration ok"):format(#NS.ShapeTargets))
