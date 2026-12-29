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
        window:Hide() Tick()
    end
end
print("Window focus on native layout roots: " .. checks .. " checks passed")
]======]
assert(loadstring(source:sub(1, stop - 1) .. body, "@window_focus_native_layout"))()
