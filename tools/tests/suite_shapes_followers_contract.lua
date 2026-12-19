-- STYLE > Shapes followers (wave 2, S2c): ShapeArt.Follow resolves a target's icon shape and bar material again
-- only after a shape setting changed (one compare on a warm read), square never asks the host, and a nameplate
-- type follows the family only while it has neither of its own bar shapes (Rounded health, Slanted health).
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

-- The resolver: every Family call counted; a setting change bumps the revision.
local revision, family, size, lean, reads = 1, "square", 2, 1, 0
local NS = { NameplateStyle = {} }
NS.Shape = {
    Revision = function() return revision end,
    Family = function() reads = reads + 1 return family end,
    Size = function() return size end,
    Lean = function() return lean end,
    IsExplicit = function() return false end,
}
-- A core 8.0 host: rounded and slanted icon shapes (steps 1-5) and the bar masks.
local hostAsks, shapes = 0, { "RECTANGLE", "ROUNDED", "SLANTED", "SLANTED_MIRROR",
    "ROUNDED_S1", "ROUNDED_S2", "ROUNDED_S4", "ROUNDED_S5",
    "SLANTED_S1", "SLANTED_MIRROR_S1", "SLANTED_S2", "SLANTED_MIRROR_S2",
    "SLANTED_S4", "SLANTED_MIRROR_S4", "SLANTED_S5", "SLANTED_MIRROR_S5" }
local hostVersion = 2
NS.HostBridge = {
    IconSkins = function() hostAsks = hostAsks + 1 return { SHAPES = shapes } end,
    HasBarShapeMedia = function() hostAsks = hostAsks + 1 return true end,
    SharedSlantedBars = function() return nil, "RIGHT_DOWN", true, true end,
    FrameShapes = function() return { version = hostVersion } end,
}
local function Set(newFamily, newSize, newLean)
    family, size, lean, revision = newFamily, newSize or size, newLean or lean, revision + 1
end
assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateShape.lua"))("MSUF_Suite", NS)
local Art, Style = NS.ShapeArt, NS.NameplateStyle

-- Square is today's look: nothing to follow and no host call.
local icon, bar = Art.Follow("cooldownManager")
Check(icon == nil and bar == nil and hostAsks == 0, "square follows nothing and never asks the host")
-- A warm read with no setting change is one compare.
reads = 0
for _ = 1, 50 do Art.Follow("cooldownManager") end
Check(reads == 0, "warm reads resolve nothing")

Set("rounded", 5)
icon, bar = Art.Follow("cooldownManager")
Check(icon == "ROUNDED_S5" and type(bar) == "table" and bar.mask:find("rounded_clean_mask_s5", 1, true),
    "rounded follows the host's rounded step icon and the size's rounded bar")
Check(select(2, Art.Follow("cooldownManager")) == bar, "the same material table again (painters compare identity)")
Set("rounded", 1)
icon, bar = Art.Follow("cooldownManager")
Check(icon == "ROUNDED_S1" and bar.mask:find("rounded_clean_mask_s1", 1, true),
    "rounded step 1 follows ROUNDED_S1 and s1 mask")
Set("rounded", 3)
icon, bar = Art.Follow("cooldownManager")
Check(icon == "ROUNDED" and bar.mask:find("rounded_clean_mask_s3", 1, true),
    "rounded step 3 keeps ROUNDED and s3 mask")
Set("slanted", 3, 2)
icon, bar = Art.Follow("cooldownManager")
Check(icon == "SLANTED_MIRROR" and bar == "RIGHT_UP", "slanted lean 2 step 3 is the mirrored icon and G3 slant")
Set("slanted", 5, 1)
icon, bar = Art.Follow("cooldownManager")
Check(icon == "SLANTED_S5" and bar == "RIGHT_DOWN_S5", "slanted step 5 uses _S5 on a v2 host")
hostVersion = 1
Set("slanted", 5, 2)
icon, bar = Art.Follow("cooldownManager")
Check(bar == "RIGHT_UP", "a v1 host falls back to G3 slanted bar mask")
hostVersion = 2
-- Each target keeps its own cache.
reads = 0
Art.Follow("buffReminders")
Check(reads == 1, "a new target resolves once")

-- A host without the slanted step icon shapes falls back to G3; without slanted icons at all, keeps icons square.
shapes = { "RECTANGLE", "ROUNDED", "SLANTED", "SLANTED_MIRROR" }
Set("slanted", 5, 1)
icon, bar = Art.Follow("actionbars")
Check(icon == "SLANTED" and bar == "RIGHT_DOWN_S5", "slanted icon falls back to step 3 on a host without step ids")
Set("rounded", 5, 1)
icon, bar = Art.Follow("actionbars")
Check(icon == "ROUNDED" and bar.mask:find("rounded_clean_mask_s5", 1, true),
    "rounded icon falls back to ROUNDED on a host without step ids")
shapes = { "RECTANGLE", "ROUNDED" }
Set("slanted", 3, 1)
icon, bar = Art.Follow("actionbars")
Check(icon == nil and bar == "RIGHT_DOWN", "slanted icons stay square on a host without them")
shapes = { "RECTANGLE", "ROUNDED", "SLANTED", "SLANTED_MIRROR" }

-- Nameplates: a plate type follows only while it keeps neither own bar shape; Blizzard's look stays square.
Set("rounded", 2, 1)
local enabled, material, power, hover = Style.NameplateShapeSettings({ look = 1 })
Check(enabled == true and type(material) == "table" and power and hover, "a plate type without own shapes follows")
Check(Style.FollowedMaterial({ look = 2 }) == nil, "Blizzard's nameplate look never follows")
Check(Style.FollowedMaterial({ look = 1, roundedHealth = true }) == nil, "own Rounded health wins")
enabled, material = Style.NameplateShapeSettings({ look = 1, enemySlantedHealth = true, slantedDirection = 4 })
Check(enabled == true and material == "LEFT_DOWN", "own Slanted health keeps its own direction")
Set("square")
Check(not Style.NameplateShapeSettings({ look = 1 }), "square leaves the plates as today")

-- Action bars: the bars and the menu preview take one rule (Catalog/ActionBars.lua); an own shape wins.
MSUF_NS = { Client = { Family = "Mainline", Flavor = "Mainline", SupportsEvent = function() return true end } }
for _, file in ipairs({ "Platform.lua", "Database.lua", "SuiteCatalog.lua", "Catalog/ActionBars.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite/Core/" .. file))("MSUF_Suite", NS)
end
NS.Skin = { GetWindowShape = function(shapeFamily) return shapeFamily ~= "square" and { shapeFamily } or nil end }
Check(NS.ActionBarButtonShape(1) == "RECTANGLE" and NS.ActionBarBackgroundShape(0, 1) == 1, "square bars as today")
Set("rounded")
Check(NS.ActionBarButtonShape(1) == "ROUNDED", "Button shape Square follows")
Check(NS.ActionBarButtonShape(2) == "CIRCLE" and NS.ActionBarButtonShape(4) == "DIAMOND", "an own Button shape wins")
Check(NS.ActionBarBackgroundShape(0, 1)[1] == "rounded", "a Square background without a border takes the panel")
Check(NS.ActionBarBackgroundShape(0, 3) == 3 and NS.ActionBarBackgroundShape(2, 1) == 1,
    "an own background shape wins, a border keeps it square")

print("suite_shapes_followers_contract ok (" .. checks .. " checks)")
