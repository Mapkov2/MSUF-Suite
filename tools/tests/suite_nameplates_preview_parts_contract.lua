-- The Nameplates preview and its settings show what the plates do: which parts a name-only plate keeps, which shared
-- settings act while only some plate types have a Suite look, and which setting a right-click on a part opens.
-- Runs the page in MSUF 8.0's menu on both clients.
local root = assert(arg[1]):gsub("\\", "/")
local OpenPage = assert(loadfile(root .. "/tools/tests/nameplates_page_fixture.lua"))(root)
local ID = "nameplates"

-- A plate that shows only the name draws no power bar (MSUF_Suite_Nameplates/Power.lua ApplyEnemy): neither does the
-- preview, until the bar or its text is edited, which shows the full plate as for the health text.
local function NameOnlyPower(mw, P, flavor)
    local Workspace, Stored = P.NameplatesWorkspace, P.NameplatesRegistry.Stored
    for _, scope in ipairs({ "enemy", "neutral" }) do
        local title, nameOnly = flavor .. " " .. scope .. ", power bar: ", scope .. "PlateNameOnly"
        assert(Workspace.Open(scope))
        local ui = Workspace.ui.preview
        local s = assert(ui.samplesByPrefix.enemy)
        local function Settle()
            mw:RunTimers(1000)
            ui:Paint()
        end
        assert(P.SetMany(ID, { [Stored(scope, "enemyPowerEnabled")] = true, [Stored(scope, "enemyPowerTextVisible")] = true }))
        Settle()
        assert(s.enemyPowerHandle:IsVisible() and s.enemyPowerTextHandle:IsVisible(), title .. "a full plate does not show it")
        assert(P.Set(ID, nameOnly, true))
        Settle()
        assert(s.name:IsVisible() and not s.bar:IsVisible(), title .. "the sample is no name-only plate")
        assert(not s.enemyPowerHandle:IsVisible() and not s.enemyPowerTextHandle:IsVisible(), title .. "it stays beside the name alone")
        for _, part in ipairs({ { "power", "Power", s.enemyPowerHandle }, { "text", "PowerText", s.enemyPowerTextHandle } }) do
            ui:Edit(part[1], part[2])
            assert(part[3]:IsVisible() and s.bar:IsVisible() and ui.body._selectedHandle == part[3],
                title .. part[2] .. " cannot be edited on a name-only plate")
        end
        assert(P.Set(ID, nameOnly, false))
    end
end

-- The cast markers and the other cast settings every plate type shares are named after the enemy plates, but each type
-- draws them by its own look (Core/NameplateCastWarning.lua MarkerStyles): any Suite look unlocks them.
local function SharedCastSettings(P, flavor)
    local rules = P.catalog[ID].rules
    local shared = { "enemyCastEnabled", "enemyCastDisplay", "enemyCastSpellName", "enemyCastSpellIcon", "enemyCastSpellTarget",
        "enemyCastImportant", "enemyCastTargetHighlight" }
    for _, marker in ipairs({ "enemyCastImportantMarker", "enemyCastOnYouMarker" }) do
        for _, field in ipairs({ "", "Size", "Position", "Color" }) do shared[#shared + 1] = marker .. field end
    end
    local function Locked(looks, scope)
        local values, list = {}, {}
        for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do values[kind .. "Look"] = kind == looks and 4 or 2 end
        assert(P.SetMany(ID, values))
        assert(P.NameplatesWorkspace.Open(scope))
        for _, key in ipairs(shared) do
            if not P.Gates[ID](rules[key], key) then list[#list + 1] = key end
        end
        return list
    end
    for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local list = Locked(kind, kind)
        assert(#list == 0, ("%s: only %s has a Suite look, yet it cannot edit %s"):format(flavor, kind, table.concat(list, ", ")))
    end
    assert(not P.Gates[ID](rules.enemyCastHeight, "enemyCastHeight"), flavor .. ": another type's look unlocked the enemy cast height")
    assert(#Locked(nil, "friendly") == #shared, flavor .. ": Blizzard's look on every type leaves cast settings open")
end

-- A right-click on any part opens its settings at a setting of that part, also when the part moves up and down only
-- (class resource, PvP marker), is a custom aura group, or has nothing but a height (its duration bar).
local function RightClick(mw, P, flavor)
    local Nav, Display, Stored = P.NameplatesNav, P.Suite.NameplateAuraDisplay, P.NameplatesRegistry.Stored
    local reveal, opened = Nav.Reveal, nil
    Nav.Reveal = function(key, opts)
        local found = reveal(key, opts)
        opened = found and key or opened
        return found
    end
    for _, scope in ipairs({ "enemy", "friendly" }) do
        assert(P.NameplatesWorkspace.Open(scope))
        local ui, aura = P.NameplatesWorkspace.ui.preview, Display.Prefix(Display.Scope(scope), Display.Containers[1])
        local element = scope .. "." .. Display.Containers[1].element
        assert(P.SetMany(ID, { [Stored(scope, "targetClassResource")] = true, [Stored(scope, "nameplateObjectives")] = true,
            [aura .. "Visible"] = true, [aura .. "DurationBar"] = true }))
        ui.compact = false
        mw:RunTimers(1000)
        ui:Paint()
        local expected = { [scope .. ".classResource"] = Stored(scope, "targetClassResourceY"),
            [scope .. ".pvpMarker"] = Stored(scope, "nameplateMarkerX"),
            [element] = aura .. "OffsetX", [element .. "DurationBar"] = aura .. "DurationBarHeight" }
        for _, handle in ipairs(ui.handles) do
            if handle:IsVisible() and handle._key:find(scope, 1, true) == 1 then
                opened = nil
                handle:Click("RightButton")
                local want = expected[handle._key]
                expected[handle._key] = nil
                assert(opened and (not want or opened == want),
                    ("%s: a right-click on %s opened %s"):format(flavor, handle._key, tostring(opened)))
            end
        end
        assert(not next(expected), flavor .. ": the sample shows no " .. tostring(next(expected)))
    end
    Nav.Reveal = reveal
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local mw, P = OpenPage(flavor)
    RightClick(mw, P, flavor)
    NameOnlyPower(mw, P, flavor)
    SharedCastSettings(P, flavor)
end
print("suite nameplates preview parts contract OK")
