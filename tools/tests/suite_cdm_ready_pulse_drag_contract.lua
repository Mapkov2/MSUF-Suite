-- "When ready" > Pulse: the sample on the canvas stands at its edge when the pulse's saved place lies past it (Edit Mode
-- allows the whole screen). Dragging the sample sideways moves the pulse sideways only; the saved height stays, also with
-- a hand that is not quite steady. Pulling the sample away from the edge still places that axis too.
-- Runs the real page in MSUF 8.0's menu on both clients.
local root = assert(arg[1]):gsub("\\", "/")
local HOST = root .. "/../MidnightSimpleUnitFrames-8.0"

local function Drags(flavor)
    arg[2], arg[3], arg[4] = flavor, HOST, "fixture"
    local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))({ nativeUnitInputs = true })
    local P, M, methods = F.P, F.M, F.world.widgets.Methods
    methods.SetMotionScriptsWhileDisabled = function() end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    F.env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
    assert(P.LoadEditors())
    local S, Page, keys = P.S, P.CDMPage, P.Suite.CDM.KEYS.ess
    local nav = P.EditorRegistry.Module(Page.ID).nav
    S.CooldownManagerSetPreview, S.CooldownManagerReleasePreview, S.CooldownManagerPreviewReady = function() end, function() end, function() end
    S.CooldownManagerSimulate = function(on) return on end
    S.CooldownManagerSpec = function() return flavor == "Forever" and 1482 or 71, "Fixture" end
    S.CooldownManagerBarEntries = function() return {} end
    S.CooldownManagerRenderPreview = function(parent)
        local bar = parent.sample or F.env.CreateFrame("Frame", nil, parent)
        parent.sample = bar
        bar:SetSize(200, 48)
        bar.items, bar.fakes, bar.names, bar.textures, bar.keys, bar.count = { bar }, {}, { "Test" }, { 101 }, { "s1" }, 1
        return bar
    end
    Page.Running = function() return true end
    assert(P.SetMany(Page.ID, { enabled = true, [keys.on] = true, [keys.readyPulse] = true, [keys.bling] = false }))
    local tabs = P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_CooldownTabs")
    tabs.tab, tabs.shared = "ess", false
    assert(M.SelectPage(Page.PAGE))
    nav.ui.body:SetSize(1500, 720)
    F.mw:RunTimers(1000)
    assert(nav.SelectPart("cooldown") and nav.Reveal(keys.readyPulse))
    local editor, cursor = assert(nav.ui.readyEditor), {}
    editor:Preview()
    nav.ui.readyTools:SetSize(400, 440)
    local host = nav.ui.readyTools.host
    Page.Cursor = function() return cursor.x, cursor.y end
    -- Drags the sample by screen pixels from the saved place; returns what the profile holds then and where the edge is.
    return function(x, y, right, up)
        assert(P.SetMany(Page.ID, { pulseX = x, pulseY = y }))
        editor:Preview()
        cursor.x, cursor.y = 500, 500
        F.MenuWorld.FireScript(host, "OnDragStart")
        cursor.x, cursor.y = 500 + right, 500 + up
        F.MenuWorld.FireScript(host, "OnUpdate")
        F.MenuWorld.FireScript(host, "OnDragStop")
        return P.Get(Page.ID, "pulseX"), P.Get(Page.ID, "pulseY"), host
    end
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local Drag = Drags(flavor)
    local function Check(what, x, y, wantedX, wantedY)
        assert(x == wantedX and y == wantedY, ("%s: %s: saved %s/%s, wanted %s/%s"):format(flavor, what, tostring(x), tostring(y),
            tostring(wantedX), tostring(wantedY)))
    end
    local x, y, host = Drag(0, 300, 40, 0)
    local right, limitX, limitY = math.floor(40 / host.unit + .5), host.limitX, host.limitY
    assert(limitY < 300 and right > 0 and right < limitX, "fixture")
    Check("a sideways drag", x, y, right, 300)
    x, y = Drag(0, 300, 40, -3)
    Check("a sideways drag with an unsteady hand", x, y, right, 300)
    x, y = Drag(-1500, 20, 0, 40)
    Check("an upward drag", x, y, -1500, 20 + right)
    x, y = Drag(0, 300, 0, -40)
    Check("a drag away from the edge", x, y, 0, limitY - right)
    x, y = Drag(10, 20, 40, -3)
    Check("a drag on the canvas", x, y, 10 + right, 20 + math.floor(-3 / host.unit + .5))
end
print("suite cooldown ready pulse drag: ok")
