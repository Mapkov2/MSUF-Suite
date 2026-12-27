-- Use the real shared combat accessor: native lockdown lags the entry event.
local root = assert(arg[1])
local locked, affecting, checks = false, false, 0
local callbacks, frames = 0, 0
MSUF_NS = { Client = { Flavor = "Mainline", IsForever = arg[2] == "Forever" }, LOCALE = "enUS" }
MSUFSuite = {}
InCombatLockdown = function() return locked end
UnitAffectingCombat = function(unit) assert(unit == "player"); return affecting end
CreateFrame = function() frames = frames + 1; error("combat accessor created a driver") end
C_Timer = { After = function() callbacks = callbacks + 1; error("combat accessor scheduled work") end }
securecallfunction = function(callback, ...) return callback(...) end
assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", MSUFSuite)
-- Bootstrap acquires the shared gate's one event frame. Reading the combat flag must allocate none.
local denyFrame = CreateFrame
CreateFrame = function() return { SetScript = function() end } end
for _, file in ipairs({ "Bootstrap", "Safety", "CombatGate", "Cosmetics" }) do
    assert(loadfile(root .. "/MSUF_Suite/Appearance/" .. file .. ".lua"))("MSUF_Suite", MSUFSuite)
end
MSUFSuite.AppearancePrimitives.CombatGate.Initialize()
CreateFrame = denyFrame
local NS = {}
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Bootstrap.lua"))("MSUF_Suite_Skin", NS)
local function Check(value, message) assert(value, message); checks = checks + 1 end
Check(not NS.IsCombatLocked(), "idle was marked combat")
Check(NS.IsCombatLocked("PLAYER_REGEN_DISABLED"), "entry event missed before lockdown")
affecting = true
Check(NS.IsCombatLocked(), "nested entry callback missed player's combat flag")
locked = true
Check(NS.IsCombatLocked(), "active lockdown was missed")
Check(not NS.IsCombatLocked("PLAYER_REGEN_ENABLED"), "exit event retained stale lockdown")
locked, affecting = false, false
Check(not NS.IsCombatLocked(), "combat state stuck after exit")
for index = 1, 1000 do NS.IsCombatLocked() end
Check(frames == 0 and callbacks == 0, "combat accessor added idle work")

-- W1D-2: real Theme + Registry + CombatGate combat-edge rollback of windowOutline
-- restores saved color immediately and delivers the color notification after combat settles.
do
    local gateFrame, gateTimer
    CreateFrame = function()
        local f = { events = {} }
        function f:RegisterEvent(ev) self.events[ev] = true end
        function f:UnregisterEvent(ev) self.events[ev] = nil end
        function f:SetScript(_, cb) self.cb = cb end
        gateFrame = f
        return f
    end
    C_Timer = {
        NewTimer = function(_, cb)
            local t = { cb = cb, cancelled = false }
            function t:Cancel() self.cancelled = true end
            gateTimer = t
            return t
        end,
        After = function(_, cb) cb() end,
    }
    local core = {}
    assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", core)
    assert(loadfile(root .. "/MSUF_Suite/Appearance/Bootstrap.lua"))("MSUF_Suite", core)
    assert(loadfile(root .. "/MSUF_Suite/Appearance/Safety.lua"))("MSUF_Suite", core)
    assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", core)
    MSUFSuite = core
    local skin = {}
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Bootstrap.lua"))("MSUF_Suite_Skin", skin)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Client.lua"))("MSUF_Suite_Skin", skin)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", skin)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Registry.lua"))("MSUF_Suite_Skin", skin)
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Theme.lua"))("MSUF_Suite_Skin", skin)
    skin.DB = {
        enabled = true,
        theme = {
            preset = "midnight", look = "midnight",
            colors = { windowOutline = { 0.9, 0.1, 0.1, 1 } },
            classColors = {}, classColorBase = {},
        },
        icons = { microMenu = { preset = "modern" } },
    }
    local notified = {}
    skin.Registry.AddListener({}, function(_, domain, key)
        if domain == "color" then notified[#notified + 1] = key end
    end)
    locked, affecting = true, true
    Check(not skin.Theme.RestoreColor("windowOutline", 0.1, 0.4, 0.6, 1, "midnight", "midnight", nil, false, nil, true)
        and skin.DB.theme.colors.windowOutline[1] == 0.9 and not core.CombatGate.IsPending("theme:color-notify"),
        "active lockdown allowed an edge rollback or queued its notification")
    locked, affecting = false, true
    Check(not skin.Theme.RestoreColor("windowOutline", 0.1, 0.4, 0.6, 1)
        and skin.DB.theme.colors.windowOutline[1] == 0.9, "ordinary writes bypassed combat entry")
    local restored = skin.Theme.RestoreColor("windowOutline", 0.2, 0.4, 0.6, 1, "midnight", "midnight", nil, false, nil, true)
    Check(restored and skin.DB.theme.colors.windowOutline[1] == 0.2, "combat-edge windowOutline rollback failed")
    Check(#notified == 0 and core.CombatGate.IsPending("theme:color-notify"),
        "combat-edge windowOutline did not defer rejected listener notification")
    affecting = false
    if gateFrame and gateFrame.events.PLAYER_REGEN_ENABLED then gateFrame:cb("PLAYER_REGEN_ENABLED") end
    if gateTimer and not gateTimer.cancelled then gateTimer.cb() end
    Check(#notified == 1 and notified[1] == "windowOutline",
        "deferred windowOutline notification was not delivered after combat")
end
print("Suite skin combat edge: " .. checks .. " checks passed (" .. (arg[2] or "Mainline") .. ")")
