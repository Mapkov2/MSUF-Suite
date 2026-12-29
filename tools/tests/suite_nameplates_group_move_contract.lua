-- The Nameplates preview: a name with Auto center on and its health bar, grouped by a Shift-click, move by the same way.
-- A name that moves sideways leaves the plate's center and hangs on the health bar from then on, so a bar that moves in the
-- same group carries it. Runs the page in MSUF 8.0's menu on both clients; anchors resolve to places as in the client.
local root = assert(arg[1]):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local ID = "nameplates"
local SCOPES = { "enemy", "neutral", "friendly", "friendlyNpc" }

local RATIO = { LEFT = { 0, .5 }, RIGHT = { 1, .5 }, TOP = { .5, 1 }, BOTTOM = { .5, 0 }, CENTER = { .5, .5 },
    TOPLEFT = { 0, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { 0, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- The low and high edge of a region on one axis (1 = x, 2 = y), in screen pixels.
local function Edges(region, axis)
    local scale = region:GetEffectiveScale()
    local size = ((axis == 1 and region.width or axis == 2 and region.height) or 0) * scale
    local low, high, start
    for index = 1, region:GetNumPoints() do
        local point, relative, relativePoint, x, y = region:GetPoint(index)
        local a, b = Edges(relative or region:GetParent(), axis)
        local target = a + (b - a) * RATIO[relativePoint or point][axis] + ((axis == 1 and x or axis == 2 and y) or 0) * scale
        local ratio = RATIO[point][axis]
        if ratio == 0 then low = target elseif ratio == 1 then high = target end
        start = start or target - size * ratio
    end
    if low and high then return low, high end
    start = start or 0
    return start, start + size
end

local function InstallWidgets(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness", "SetTextHeight", "SetPointsOffset", "ClearTextureSlice",
        "AddMaskTexture", "RemoveMaskTexture", "SetVertexOffset", "SetGradient" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
    function methods:CreateMaskTexture() return self:CreateTexture() end
    function methods:GetUnboundedStringWidth() return self:GetStringWidth() end
    function methods:IsVisible()
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    function methods:GetCenter()
        local left, right = Edges(self, 1)
        local bottom, top = Edges(self, 2)
        local scale = self:GetEffectiveScale()
        return (left + right) / 2 / scale, (bottom + top) / 2 / scale
    end
end

local function OpenPage(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallWidgets })
    local env = mw.env
    local input = { x = 400, y = 300 }
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown, env.IsAltKeyDown = function() return false end, function() return false end
    env.IsShiftKeyDown = function() return input.shift == true end
    env.GetCursorPosition = function() return input.x, input.y end
    env.IsMouseButtonDown = function() return input.pressed == true end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.AbbreviateLargeNumbers = function(value) return math.floor(value / 1000) .. "K" end
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name)
            local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
            return loaded, loaded
        end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    env.C_CVar.GetCVar = function() return "1" end
    env.C_GameRules = { IsGameRuleActive = function() return false end }
    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = mw.world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    Load("MSUF_Suite", {})
    local P = {}
    assert(env.MSUFSuite.Database.Initialize(nil))
    env.MSUFSuite.Suite.Config(ID).enabled = true
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    -- Suite plates with a health bar for every plate type.
    assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true,
        friendlyNamesOnly = 4, friendlyNPCs = 2 }))
    P.PreviewSnap.SetEnabled(false) -- a snap would round the way to another part's edge
    assert(mw.M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    return mw, P, input
end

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
