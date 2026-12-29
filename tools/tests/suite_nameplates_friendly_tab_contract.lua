-- The Friendly tab of the Nameplates page in MSUF 8.0's menu, on both clients: what a try-out leaves behind.
local root = assert(arg[1]):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local ID = "nameplates"

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local P, mw = support.MenuOptions(root, flavor, host)
    local env, M = mw.env, mw.M
    env.AbbreviateLargeNumbers = function(value) return math.floor(value / 1000) .. "K" end
    env.TotemFrame = false -- MSUF repaints its totems with a color; the menu world has no real frame for them
    MenuWorld.InstallColorSelect(mw)
    P.S.Config(ID).enabled = true
    assert(M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    local Workspace = P.NameplatesWorkspace
    local ui = Workspace.ui.preview
    local function Open(tab)
        assert(Workspace.Open(tab))
        mw:RunTimers(1000)
        ui:Paint()
    end

    -- 1. Cancel in the Friendly NPC Color picker leaves the MSUF profile as it was: no entry stays none, an own color
    -- comes back, and the preview draws the same name.
    do
        local db = assert(P.Suite.HostBridge.CurrentFrameProfile())
        local color = assert(P.NameplateFonts.FriendlyNPCColorTarget())
        assert(P.SetMany(ID, { friendlyNPCs = 5, friendlyNpcPlateNameTypeColor = true }))
        local function Try(cancel)
            local widgets, panel = M.Widgets, nil
            local open = widgets.OpenColorContextPicker
            widgets.OpenColorContextPicker = function(...) panel = open(...) return panel end
            color.openPicker(env.UIParent, { title = "Friendly NPC Color", maxTargets = 1 }, { color })
            widgets.OpenColorContextPicker = open
            panel:Apply(1, 0, 0)
            assert(db.npcColors.friendly.r == 1 and db.npcColors.friendly.g == 0, flavor .. ": the picker did not try the color")
            panel:Finish(cancel)
        end
        local function Name()
            Open("friendlyNpc")
            return table.concat({ ui.samplesByPrefix.friendly.nameText:GetTextColor() }, "/")
        end
        for _, others in ipairs({ false, true }) do
            db.npcColors = others and { enemy = { r = .5, g = 0, b = 0 } } or nil
            local before = Name()
            Try(true)
            local left = db.npcColors and db.npcColors.friendly
            assert(left == nil, flavor .. ": Cancel stored a color" .. (left and (" %s/%s/%s"):format(left.r, left.g, left.b) or ""))
            assert(others == (db.npcColors ~= nil) and (not others or db.npcColors.enemy.r == .5), flavor .. ": Cancel changed other NPC colors")
            assert(not P.Suite.HostBridge.HasFriendlyNPCColor() and Name() == before, flavor .. ": Cancel left another preview color")
        end
        db.npcColors = { friendly = { r = .2, g = .4, b = .6 } }
        Try(true)
        assert(db.npcColors.friendly.r == .2 and db.npcColors.friendly.b == .6, flavor .. ": Cancel lost the player's own color")
        Try(false)
        assert(db.npcColors.friendly.r == 1, flavor .. ": a picked color was not kept")
        db.npcColors = nil
    end

    -- 2. A health part opens the whole plate of a Name only type to edit it. The overview keeps showing the type as set.
    assert(P.SetMany(ID, { friendlyNamesOnly = 2, friendlyNPCs = 5 }))
    for _, part in ipairs({ "health", "healthText" }) do
        Open("friendly")
        P.NameplatesNav.SelectPart(part, { show = true })
        mw:RunTimers(1000)
        ui:Paint()
        assert(ui.samplesByPrefix.friendly.bar:IsShown(), flavor .. ": the picked part has no plate to edit")
        Open("all")
        for index, info in ipairs(P.NameplatesMultiPreview.SAMPLES) do
            if info.side == "friendly" then
                assert(not ui.groupPreview.samples[index].sample.bar:IsShown(),
                    ("%s: All nameplates shows %s with a health bar after %s was picked"):format(flavor, info.label, part))
            end
        end
    end

    -- 3. The tile "Bars, names in my group": health bars for every friendly player, names for the group alone.
    do
        local GROUP_NAMES_ONLY, BARS_GROUP_NAMES = 3, 5
        local rule = P.catalog[ID].rules.friendlyNamesOnly
        assert(rule.choices[GROUP_NAMES_ONLY] == "Names only: party / raid" and rule.choices[4] == "Health bars"
            and #rule.choices == BARS_GROUP_NAMES, flavor .. ": the saved display choices moved")
        Open("enemy") -- another type ends the whole-plate view of the part picked above
        Open("friendly")
        P.NameplatesNav.SelectPart("name", { kind = "friendly" })
        mw:RunTimers(1000)
        local tile
        for _, button in ipairs(P.NameplatesAllSettings.Current(ui).groups["Pick a look"].shown[1].widgets) do
            if P.HM.GetControlLabel(button):GetText() == P.Tr("Bars, names in my group") then tile = button end
        end
        assert(tile, flavor .. ": the tile is gone")
        tile:GetScript("OnClick")(tile)
        mw:RunTimers(1000)
        assert(P.Get(ID, "friendlyNamesOnly") == BARS_GROUP_NAMES and P.S.Set(ID, "friendlyNamesOnly", BARS_GROUP_NAMES),
            ("%s: the tile chose display %s"):format(flavor, tostring(P.Get(ID, "friendlyNamesOnly"))))
        -- The selected name always shows, to edit it.
        P.NameplatesNav.SelectPart("plate", { kind = "friendly" })
        ui.textSample = nil
        local sample = ui.samplesByPrefix.friendly
        for _, outsider in ipairs({ false, true }) do
            ui.friendlyOutsider = outsider
            ui:Paint()
            assert(sample.bar:IsShown() and not sample.metrics.namesOnly, flavor .. ": the preview shows no health bar")
            assert(sample.name:IsShown() == not outsider, flavor .. ": the preview shows the wrong names")
        end
        ui.friendlyOutsider = false
        local ok, reason = P.RuleEnabled(ID, P.catalog[ID].rules.friendlyHealthWidthDelta, nil, true)
        assert(ok, flavor .. ": the health bar settings are locked: " .. tostring(reason))
    end
end
print("PASS Friendly tab: a cancelled color, a picked part and the group look keep what the player set")
