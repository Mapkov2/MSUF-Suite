-- MSUF's layer overview keeps one row per setting (MSUF_Menu2_LayerOverview.lua AddRow: the last row of an id
-- wins). The Suite's nameplate rows must name each setting once, under the plate type that draws it.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")

local function Provider(ns)
    local db, rules = ns.Suite.Config("nameplates"), ns.Suite.catalog.nameplates.rules
    local p = { Suite = ns, S = ns.Suite, catalog = ns.Suite.catalog, HM = {}, Tr = function(text) return text end,
        LoadEditors = function() return true end, DamageMeterWindow = { Selected = function() return 1 end },
        MinimapPreviewMeta = { HANDLES = { ornament = { layer = { "ornamentPlacement", front = 1, back = 2 } } } } }
    function p.Get(id, key) return ns.Suite.Config(id)[key] end
    p.SetMany = ns.Suite.SetMany
    for _, file in ipairs({ "Menu/EditorRegistry", "Menu/EditorHomes", "Pages/Nameplates/NameplatesEditorLayers",
        "Pages/Nameplates/NameplatesRegistryData", "Pages/Nameplates/NameplatesRegistryData2",
        "Pages/Nameplates/NameplatesRegistryData3", "Pages/Nameplates/NameplatesHomesData",
        "Pages/Nameplates/NameplatesRegistry", "Pages/Nameplates/NameplatesElements",
        "Pages/Nameplates/NameplatesPreviewState", "Pages/Nameplates/NameplatesEditorGeometry",
        "Pages/Nameplates/NameplatesLayerRows", "Pages/DamageMeter/DamageMeterPreviewGeometry", "Menu/PreviewLayerMenu", "Menu/LayerProvider" }) do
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
    for key, rule in pairs(rules) do
        if key:match("Layer$") and rule.max == 30 then db[key] = 30 end
    end
    local rows = {}
    p.LayerProvider.Rows({ Layer = function(_, row)
        assert(not rows[row.id], client .. row.id .. " is listed under " .. (rows[row.id] or row).scope .. " and " .. row.scope)
        rows[row.id] = row
    end })
    for key, rule in pairs(rules) do
        if key:match("Layer$") and rule.max == 30 then
            local row = assert(rows["suite.nameplates." .. key], client .. key)
            assert(row.value == 30 and not row.automatic, client .. key .. " did not show 30")
            row.edit:set(row.value)
            assert(db[key] == 30, client .. key .. " changed on Enter at 30")
            for value = 1, 30 do
                assert(row.edit:set(value) and db[key] == value, client .. key .. " did not store " .. value)
            end
        end
    end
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
