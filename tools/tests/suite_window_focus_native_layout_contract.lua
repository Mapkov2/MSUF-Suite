-- The talents/spellbook and bank windows keep their methods unhooked, because they
-- feed protected clicks (Safety.NativeLayoutRoot). What the Suite's own title strip
-- and grip do to them has to reach the focus veils and the outline another way.
local root = assert(arg[1], "Suite root required")
local file = assert(io.open(root .. "/tools/tests/suite_window_focus_contract.lua", "rb"))
local source = file:read("*a"); file:close()
local stop = assert(source:find('    local a = Native("CharacterFrame"', 1, true))
local body = [======[
    NS.WindowActionSkin = NS.WindowActionSkin or { Yield = function() end }
    NS.DB.windowControls.enabled = true
    NS.SuiteOwnership.OwnsWindowGeometry = function() return false end
    NS.SuiteCore().HostBridge = { WithMenuHistory = function(_, _, commit) return commit() end }
    local cursorX = 500
    GetCursorPosition = function() return cursorX, 500 end
    local function Open(name, left)
        UIPanelWindows[name] = { area = "left" }
        local frame = Native(name, left, 100, 500, 500)
        frame.CloseButton = Frame(name .. "CloseButton", frame, "Button")
        Check(W.Attach(frame, "windows"), name .. " got no window controls")
        return frame, W.states[frame], F.records[frame]
    end
    -- The dimmed window must stay clear where the dragged one covers it.
    local function Covered(dimmed, record)
        for _, veil in ipairs(dimmed.veils) do
            if veil.dim and Intersects(veil.rect, record.rect) then return true end
        end
        return false
    end
    local function Release()
        held = false
        driver.scripts.OnEvent(driver, "GLOBAL_MOUSE_UP")
        Tick()
    end
    -- A rounded outline lives under UIParent and copies the window's scale, as
    -- WindowFocusVisual.PaintRoundOutline and MatchWindowScale do.
    local shells = {}
    NS.Registry.GetSurface = function(target) return shells[target] end
    NS.WindowFocusVisual.PaintRoundOutline = function(target, art, _, _, _, _, _, strata, level, _, _, _, _, scale)
        art = art or Frame(nil, UIParent)
        if strata then art:SetFrameStrata(strata) art:SetFrameLevel(level) end
        art:SetScale((scale or target:GetEffectiveScale()) / UIParent:GetEffectiveScale())
        art:Show()
        return art
    end
    local function Round(window)
        local geometry = NS.DB.geometry
        geometry.family, geometry.radius, geometry.border = "round", 12, 1
        NS.DB.theme.windowOutline = 2
        local shell = { target = window, visible = true, spec = { role = "shell", radius = 8, inset = 0 } }
        shell.geometry, shells[window] = NS.Geometry.Resolve(shell.spec), shell
        listeners[F](F, "appearance", "windowOutline")
    end
    local character, _, characterRecord = Open("CharacterFrame", 100)
    -- The Professions window is the control: its own method hooks report everything.
    for _, name in ipairs({ "ProfessionsFrame", "PlayerSpellsFrame", "BankFrame" }) do
        local hooks = #nativeHooks
        local window, controls, record = Open(name, 900)
        for index = hooks + 1, #nativeHooks do
            Check(name == "ProfessionsFrame" or nativeHooks[index][1] ~= window, name .. " got a hooked method")
        end
        Tick() Tick()
        Check(F.active == record and Dimmed(character) and not driver.scripts.OnUpdate, name .. " did not take the focus")
        held = true
        Click(controls.titleDrag) Tick()
        controls.titleDrag.scripts.OnDragStart(controls.titleDrag)
        for step = 1, 3 do
            window.left = 900 - 200 * step
            Tick()
            Check(record.rect.left == window.left and Dimmed(character) and not Covered(characterRecord, record),
                name .. " was dragged below the dimming of the window behind it")
        end
        held = false
        controls.titleDrag.scripts.OnDragStop(controls.titleDrag)
        Release()
        Check(not driver.scripts.OnUpdate and not driver.events.GLOBAL_MOUSE_UP, name .. " left a movement updater running")

        held, cursorX = true, 500
        Click(controls.grip) Tick()
        controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
        cursorX = 900
        controls.grip.scripts.OnUpdate(controls.grip) Tick()
        Check(window.scale > 1 and record.rect.width == 500 * window.scale and not Covered(characterRecord, record),
            name .. " was resized below the dimming of the window behind it")
        held = false
        controls.grip.scripts.OnMouseUp(controls.grip)
        Release()
        Check(not driver.scripts.OnUpdate and not driver.events.GLOBAL_MOUSE_UP, name .. " left a resize updater running")

        -- Every way the Suite scales the window: grip, reset, stored scale and switch-off.
        Round(window)
        local outline = assert(record.roundOutline, name .. " has no rounded outline")
        local function CheckOutline(scale, when)
            Check(window.scale == scale and outline:IsShown() and outline.scale == scale,
                name .. " kept the outline of its old scale " .. when)
        end
        CheckOutline(window.scale, "on opening")
        cursorX = 900
        controls.grip.scripts.OnMouseDown(controls.grip, "LeftButton")
        held, cursorX = true, 500
        controls.grip.scripts.OnUpdate(controls.grip)
        CheckOutline(1, "while its grip was dragged")
        held = false
        controls.grip.scripts.OnMouseUp(controls.grip)
        NS.DB.windowControls.scales[name] = 0.8
        W.Refresh()
        CheckOutline(0.8, "after a profile switch")
        window:Hide()
        window.scale = 1 -- Blizzard's own layout while the window is closed.
        window:Show()
        CheckOutline(0.8, "after reopening")
        W.ResetScales()
        CheckOutline(1, "after a reset")
        NS.DB.windowControls.scales[name] = 0.8
        W.Refresh()
        W.SetEnabled(false)
        CheckOutline(1, "with the window controls switched off")
        NS.DB.windowControls.enabled = true
        NS.DB.windowControls.scales[name] = nil
        window:Hide() Tick()
    end
end
print("Window focus on native layout roots: " .. checks .. " checks passed")
]======]
assert(loadstring(source:sub(1, stop - 1) .. body, "@window_focus_native_layout"))()
