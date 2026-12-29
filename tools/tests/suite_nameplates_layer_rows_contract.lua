-- MSUF's layer overview keeps one row per setting (MSUF_Menu2_LayerOverview.lua AddRow: the last row of an id
-- wins). The Suite's nameplate rows must name each setting once, under the plate type that draws it.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")

local function Provider(ns)
    local db, rules = ns.Suite.Config("nameplates"), ns.Suite.catalog.nameplates.rules
    local p = { Suite = ns, S = ns.Suite, catalog = ns.Suite.catalog, HM = {}, Tr = function(text) return text end,
        LoadEditors = function() return true end, DamageMeterPreviewGeometry = { AUTO = {} },
        MinimapPreviewMeta = { HANDLES = { ornament = { layer = { "ornamentPlacement", front = 1, back = 2 } } } } }
    function p.Get(id, key) return ns.Suite.Config(id)[key] end
    for _, file in ipairs({ "Menu/EditorRegistry", "Menu/EditorHomes", "Pages/Nameplates/NameplatesEditorLayers",
        "Pages/Nameplates/NameplatesRegistryData", "Pages/Nameplates/NameplatesRegistryData2",
        "Pages/Nameplates/NameplatesRegistryData3", "Pages/Nameplates/NameplatesHomesData",
        "Pages/Nameplates/NameplatesRegistry", "Pages/Nameplates/NameplatesElements",
        "Pages/Nameplates/NameplatesPreviewState", "Pages/Nameplates/NameplatesEditorGeometry",
        "Pages/Nameplates/NameplatesLayerRows", "Menu/PreviewLayerMenu", "Menu/LayerProvider" }) do
        assert(loadfile(root .. "/MSUF_Suite_Options/" .. file .. ".lua"))("MSUF_Suite_Options", p)
    end
    return p, db, rules
end

for _, forever in ipairs({ false, true }) do
    local ns = H.Setup({ root = root, forever = forever })
    local p, db, rules = Provider(ns)
    local client = forever and "Forever: " or "Retail: "
    -- Enemy and Friendly draw with the Suite and show player items; Neutral and Friendly NPC keep Blizzard's look.
    db.enabled, db.enemyLook, db.friendlyLook, db.neutralLook, db.friendlyNpcLook = true, 4, 4, 2, 2
    db.enemyStatusRace, db.friendlyStatusLeader, db.enemyStatusDead, db.neutralStatusDead = true, true, true, true
    local rows = {}
    p.LayerProvider.Rows({ Layer = function(_, row)
        assert(not rows[row.id], client .. row.id .. " is listed under " .. (rows[row.id] or row).scope .. " and " .. row.scope)
        rows[row.id] = row
    end })
    for _, side in ipairs({ "enemy", "friendly" }) do
        for _, item in ipairs(ns.NameplateStyle.Status) do
            local key = side .. item.key .. "Layer"
            local row = rows["suite.nameplates." .. key]
            assert((row ~= nil) == (rules[key] ~= nil), client .. key .. " lost its row")
            assert(not row or row.scope == p.NameplatesEditorGeometry.PlateLabel(side), client .. key .. " is on the wrong plate type")
        end
    end
    local function Enabled(key) return rows["suite.nameplates." .. key .. "Layer"].enabled end
    assert(Enabled("enemyStatusRace") and Enabled("friendlyStatusLeader"), client .. "a shown player item reads as off")
    -- An item every plate type can show keeps a row for each of them.
    assert(Enabled("enemyStatusDead") and not Enabled("neutralStatusDead") and rows["suite.nameplates.friendlyNpcStatusDeadLayer"],
        client .. "the dead text lost a plate type")
end
print("Suite nameplate layer rows: each setting once, under the plate type that draws it")
