local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
for _, flavor in ipairs(arg[2] and { arg[2] } or { "Mainline", "Forever" }) do
    local pad, kiosk, keybind, nativeClicks, fallback = false, false, false, 0, 0
    local W = H.New(root, flavor, { clientSecurity = true, clientCombatOrder = true, beforeModules = function(world)
        local G = world.G
        G.InputUtil = { IsGamepadUIEnabled = function() return pad end }
        G.Kiosk = { IsEnabled = function() return kiosk end }
        G.KeybindFrames_InQuickKeybindMode = function() return keybind end
        G.PVEFrame_ToggleFrame = function() fallback = fallback + 1 end
        G.ToggleGroupFinderFrame = function() fallback = fallback + 1 end
        G.LFDMicroButton = world.New("Button", nil, world.root)
        G.LFDMicroButton:SetScript("OnClick", function()
            assert(world.secure, "Gamepad group finder opened in addon context")
            nativeClicks = nativeClicks + 1
        end)
    end })
    H.Enable(W, { dungeonButton = true })
    local button = assert(W.MM.dungeonButton)
    W.Click(button)
    -- The mouse UI delegates too: the group finder toggle run from addon
    -- code leaves the window's tab and category dropdown tainted.
    assert(nativeClicks == 1 and fallback == 0, "mouse shortcut opened group finder from addon code")
    local menu = W.New("Frame", nil, W.root)
    W.G.LFDMicroButton:SetParent(menu)
    menu:Hide()
    W.Click(button)
    assert(nativeClicks == 2 and fallback == 0, "a hidden micro menu sent the shortcut to the addon's own toggle")
    menu:Show()
    local native = W.G.LFDMicroButton
    native:Hide()
    W.Click(button)
    assert(nativeClicks == 3 and fallback == 0, "a native button hidden by another addon left the shortcut dead")
    native:Show()
    -- Without a usable native button nothing opens: Blizzard disables it while the game menu is up.
    local function Refused(change, restore, message)
        local before = nativeClicks
        change()
        W.Click(button)
        assert(nativeClicks == before and fallback == 0, message)
        restore()
        W.Click(button)
        assert(nativeClicks == before + 1 and fallback == 0, message .. ": the shortcut stayed dead afterwards")
    end
    local forbidden = native.IsForbidden
    local function Unusable(input)
        Refused(function() native:Disable() end, function() native:Enable() end, input .. ": a disabled native button")
        Refused(function() W.G.LFDMicroButton = nil end, function() W.G.LFDMicroButton = native end, input .. ": a missing native button")
        Refused(function() native.IsForbidden = function() return true end end, function() native.IsForbidden = forbidden end,
            input .. ": a forbidden native button")
    end
    Unusable("mouse")
    if flavor == "Forever" then
        pad = true
        assert(not button:IsProtected(), "ordinary minimap host became protected")
        Unusable("Gamepad")
        Refused(function() native:Hide() end, function() native:Show() end, "Gamepad: a hidden native button")
        pad = false
        local before = nativeClicks
        W.Click(button)
        pad = true
        W.Click(button)
        assert(nativeClicks == before + 2 and fallback == 0, "a change between pad and pointer lost the native button")
    end
    local beforeHidden = nativeClicks + fallback
    assert(W.S.Set("minimap", "dungeonButton", false))
    W.Click(button)
    assert(nativeClicks + fallback == beforeHidden, "disabled shortcut opened a window")
    assert(W.S.Set("minimap", "dungeonButton", true))
    for _, block in ipairs({ "kiosk", "keybind", "edit", "combat", "disabled" }) do
        local before = nativeClicks + fallback
        kiosk, keybind, W.S.editMode = block == "kiosk", block == "keybind", block == "edit"
        if block == "combat" then W.SetCombat(true) end
        if block == "disabled" then assert(W.S.Set("minimap", "enabled", false)) end
        W.Click(button)
        assert(nativeClicks + fallback == before, block .. " still opened a window")
        if block == "combat" then W.SetCombat(false) end
    end
end
print("Dungeon shortcut: mouse/Gamepad native delegate, blocking states and unprotected host passed")
