-- The Nameplates preview: a name with Auto center on and its health bar, grouped by a Shift-click, move by the same way.
-- A name that moves sideways leaves the plate's center and hangs on the health bar from then on, so a bar that moves in the
-- same group carries it. Runs the page in MSUF 8.0's menu on both clients; anchors resolve to places as in the client.
local root = assert(arg[1]):gsub("\\", "/")
local OpenPage = assert(loadfile(root .. "/tools/tests/nameplates_page_fixture.lua"))(root)
local ID = "nameplates"
local SCOPES = { "enemy", "neutral", "friendly", "friendlyNpc" }

local function CheckScope(mw, P, input, flavor, scope)
    local Workspace = P.NameplatesWorkspace
    assert(Workspace.Open(scope))
    local ui = Workspace.ui.preview
    local function Settle()
        mw:RunTimers(1000)
        ui:Paint()
    end
    Settle()
    local kit, s = ui.kit, assert(ui.samplesByPrefix[ui.sampleKind])
    assert(s.name:IsVisible() and s.bar:IsVisible(), scope .. ": the sample shows no name or no health bar")

    -- The middle of the name's letters and of the health bar, from the plate's center in plate units.
    local function Places()
        local cellX, cellY = s.cell:GetCenter()
        local nameX, nameY = s.name:GetCenter()
        local barX, barY = s.bar:GetCenter()
        local room = s.name:GetWidth() - math.min(s.nameText:GetWidth(), s.nameText:GetStringWidth())
        local justify = s.nameText:GetJustifyH()
        nameX = nameX + (justify == "LEFT" and -room / 2 or justify == "RIGHT" and room / 2 or 0)
        return nameX - cellX, nameY - cellY, barX - cellX, barY - cellY
    end
    local function Run(region, script)
        local handler = region:GetScript(script)
        if handler then handler(region, "LeftButton") end
    end
    local function Click(region, shift)
        input.shift, input.pressed = shift, true
        Run(region, "OnMouseDown")
        input.pressed = false
        Run(region, "OnMouseUp")
        Run(region, "OnClick")
        input.shift = false
    end
    local function Drag(region, dx, dy)
        local scale = region:GetEffectiveScale()
        input.pressed = true
        Run(region, "OnMouseDown")
        for part = 1, 2 do
            input.x, input.y = 400 + dx * scale * part / 2, 300 + dy * scale * part / 2
            Run(region, "OnUpdate")
        end
        input.pressed = false
        Run(region, "OnMouseUp")
        Run(region, "OnClick")
        input.x, input.y = 400, 300
    end

    local start = { [scope .. "CenterName"] = true, [scope .. "NameOffsetX"] = -37, [scope .. "NameOffsetY"] = 3,
        [scope .. "HealthOffsetX"] = 6, [scope .. "HealthOffsetY"] = -2 }
    -- Selects lead, adds a second part with a Shift-click, moves lead and compares the ways the name and the health bar went.
    local function Case(title, centered, lead, second, move, name, bar)
        title = ("%s %s, %s: "):format(flavor, scope, title)
        kit:Ungroup()
        start[scope .. "CenterName"] = centered
        assert(P.SetMany(ID, start))
        Settle()
        local nameX, nameY, barX, barY = Places()
        Click(lead)
        if second then
            Click(second, true)
            assert(kit:Grouped(lead) and kit:Grouped(second), title .. "the Shift-click made no group")
        end
        assert(mw.M.SyncExternalHistoryState())
        local steps = #mw.M.historyUndo
        move(lead)
        Settle()
        local nameX2, nameY2, barX2, barY2 = Places()
        local function Check(part, dx, dy, want)
            -- Offsets are whole units; centered letters can start on a half one.
            assert(math.abs(dx - want[1]) <= .51 and math.abs(dy - want[2]) <= .51,
                ("%sthe %s moved %.1f, %.1f instead of %d, %d"):format(title, part, dx, dy, want[1], want[2]))
        end
        Check("health bar", barX2 - barX, barY2 - barY, bar)
        Check("name", nameX2 - nameX, nameY2 - nameY, name)
        assert(P.Get(ID, scope .. "CenterName") == (centered and name[1] == 0), title .. "Auto center is wrong after the move")
        assert(#mw.M.historyUndo == steps + 1, title .. "the move is not one undo step")
    end
    local function By(dx, dy) return function(lead) Drag(lead, dx, dy) end end
    local function Arrow(dx, dy)
        return function()
            mw.world.widgets:AdvanceTime(1) -- the same key again at the same moment is one press
            assert(kit:Arrow(dx, dy), "the arrow press was refused")
        end
    end
    local still = { 0, 0 }

    Case("both dragged straight up", true, s.name, s.bar, By(0, 10), { 0, 10 }, { 0, 10 })
    Case("both dragged, name not centered", false, s.name, s.bar, By(20, 10), { 20, 10 }, { 20, 10 })
    Case("the name alone", true, s.name, nil, By(20, 5), { 20, 5 }, still)
    Case("the name with the health value", true, s.name, s.healthText, By(20, 5), { 20, 5 }, still)
    -- An exact X in the selection bar places only the selected part, also while the group is marked.
    Case("an exact X for the grouped name", true, s.bar, s.name, function()
        ui:Select(s.name)
        assert(kit:Grouped(s.bar), "selecting a member ended the group")
        local edit = ui.selection.axisX.edit
        edit:GetScript("OnEditFocusGained")(edit)
        edit:SetText("20")
        edit:GetScript("OnEnterPressed")(edit)
    end, { 20, 0 }, still)
    Case("both dragged by the name", true, s.name, s.bar, By(20, 0), { 20, 0 }, { 20, 0 })
    Case("both dragged diagonally by the bar", true, s.bar, s.name, By(-20, 10), { -20, 10 }, { -20, 10 })
    Case("both with an arrow key", true, s.name, s.bar, Arrow(1, 0), { 1, 0 }, { 1, 0 })

    if scope == "enemy" or scope == "friendly" then
        local key = scope .. "IdentityIcon"
        local only = scope == "friendly" and "friendlyNamesOnly" or "enemyPlateNameOnly"
        local previous = P.Get(ID, only)
        kit:Ungroup()
        ui.enemyPlayer = scope == "enemy"
        assert(P.SetMany(ID, { [key .. "s"] = 2, [key .. "X"] = -3, [key .. "Y"] = 0, [scope .. "CenterName"] = false }))
        Settle()
        for _, nameOnly in ipairs({ false, true }) do
            local display = scope == "friendly" and (nameOnly and 2 or 4) or nameOnly
            assert(P.SetMany(ID, { [only] = display, [key .. "Right"] = nameOnly }))
            Settle()
            local handle = assert(s.identityHandle, "missing " .. key)
            assert(handle:IsVisible() and s.identitySamples[1]:IsVisible() and not s.identitySamples[2]:IsShown()
                and s.name:IsVisible() and s.bar:IsVisible() ~= nameOnly, "class and name missing on " .. scope)
            local x, y = P.Get(ID, key .. "X"), P.Get(ID, key .. "Y")
            local function Position(region)
                local x, y = region:GetCenter()
                local a, b = s.cell:GetCenter()
                return x - a, y - b
            end
            local nx, ny = Position(s.name)
            local ix, iy = Position(s.identitySamples[1])
            Click(handle)
            Drag(handle, 11, -7)
            Settle()
            local function Moved(region, a, b, dx, dy)
                local left, top = Position(region)
                assert(math.abs(left - a - dx) < .51 and math.abs(top - b - dy) < .51,
                    ("%s %s moved by %g %g, wanted %g %g"):format(scope, key, left - a, top - b, dx, dy))
            end
            Moved(s.name, nx, ny, 0, 0)
            Moved(s.identitySamples[1], ix, iy, 11, -7)
            assert(P.Get(ID, key .. "X") == x + 11 and P.Get(ID, key .. "Y") == y - 7, "icon drag changed wrong settings")
            Click(s.name)
            Click(handle, true)
            assert(kit:Grouped(handle) and kit:Grouped(s.name), "class icon cannot join the name group")
            Drag(s.name, 9, 6)
            Settle()
            Moved(s.name, nx, ny, 9, 6)
            Moved(s.identitySamples[1], ix, iy, 20, -1)
            kit:Ungroup()
            if scope == "friendly" then
                assert(P.SetMany(ID, { friendlyStatusGroup = true, nameplateGroupPointer = true }))
                Settle()
                local group = assert(s.statusSamples.StatusGroup, "missing raid group").frame
                local arrow = assert(s.pvpMarker, "missing group pointer")
                assert(group:IsVisible() and arrow:IsVisible(), "group marker hidden beside the name")
                for _, marker in ipairs({ group, arrow }) do
                    local gx, gy = Position(marker)
                    Click(marker)
                    Drag(marker, 5, -4)
                    Settle()
                    Moved(marker, gx, gy, 5, -4)
                    Moved(s.name, nx, ny, 9, 6)
                    Moved(s.identitySamples[1], ix, iy, 20, -1)
                end
                assert(P.SetMany(ID, { friendlyStatusGroup = false, nameplateGroupPointer = false }))
                Settle()
            end
        end
        ui.enemyPlayer = false
        assert(P.SetMany(ID, { [only] = previous, [key .. "s"] = 1 }))
        Settle()
        assert(not s.identityHandle:IsShown(), "class icon handle still active after disabling")
    end

    -- The health threshold line moves in percent of the bar: it takes no part in a group of parts that move in pixels.
    if s.prefix ~= "enemy" then return end
    local title, percent = flavor .. " " .. scope .. ", threshold line: ", scope .. "ThresholdPercent"
    kit:Ungroup()
    assert(P.SetMany(ID, { [scope .. "ThresholdEnabled"] = true, [percent] = 20 }))
    Settle()
    local line = assert(s.thresholdHandle)
    assert(line:IsVisible() and line.keyX == percent, title .. "it has no handle")
    Click(s.name)
    Click(line, true)
    assert(not kit:Grouped(line), title .. "a Shift-click put it into a group")
    Click(s.name)
    Arrow(1, 0)()
    Settle()
    assert(P.Get(ID, percent) == 20, title .. "moving another part changed its percentage")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local mw, P, input = OpenPage(flavor)
    for _, scope in ipairs(SCOPES) do CheckScope(mw, P, input, flavor, scope) end
end
print("suite nameplates group move contract OK")
