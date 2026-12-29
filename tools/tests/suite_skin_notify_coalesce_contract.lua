-- Settings notifications arrive once per slider tick or colour-picker move.
-- The listeners whose work is a full pass (the Micro Bar skin, the character
-- stats fonts) and the public appearance signal (MSUF menus and Suite HUD
-- modules repaint on it) run once per frame, after that frame's writes.
-- Real Registry, Safety, MicroMenuStates.lua, MicroMenu.lua and
-- CharacterStats.lua; the public signal is covered in
-- suite_skin_absorption_contract.lua.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end

securecallfunction = function(callback, ...) return callback(...) end
local timers = {}
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
local function NextFrame()
    local pending = timers
    timers = {}
    for _, callback in ipairs(pending) do callback() end
end

local function Frame(name, parent)
    local frame = { name = name, parent = parent }
    function frame:GetName() return self.name end
    function frame:GetParent() return self.parent end
    function frame:GetObjectType() return "Frame" end
    function frame:IsForbidden() return false end
    function frame:IsProtected() return false, false end
    return setmetatable(frame, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return Noop end
    end })
end
CreateFrame = function() return Frame() end

local locked = false
local deferred = {}
local passes, layouts, visuals = 0, 0, 0
local NS = {
    Client = { isForever = false },
    IsCombatLocked = function() return locked end,
    MicroMenuLoadConditions = {},
    DB = { icons = { microMenu = { iconStyle = "blizzard", tint = "native", layoutMode = "blizzard",
        buttonBackground = false, buttonBorder = 0, barBackground = false, barBorder = 0 } } },
    CombatGate = { RunOrDefer = function(key, callback)
        if locked then
            deferred[key] = callback
            return false, "combat"
        end
        callback()
        return true
    end },
    MicroMenuVisual = {
        Prepare = function() return true end,
        Apply = function()
            visuals = visuals + 1
            return true
        end,
        Restore = function() return true end,
    },
    OwnedMicroBar = {
        Apply = function(root)
            layouts = layouts + 1
            return root, "blizzard"
        end,
        GetFrames = function() return nil end,
        TrackHoverButtons = function() passes = passes + 1 end,
        Disable = function() return true end,
        HoverEnter = Noop, HoverLeave = Noop,
    },
    Surface = { Attach = function() return {} end, SetVisible = function() return true end },
}
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/Registry.lua", "Adapters/AdapterKit.lua",
    "Adapters/MicroMenuStates.lua", "Adapters/MicroButtonAppearance.lua", "Adapters/MicroMenu.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end
local Registry = NS.Registry

-- The Micro Bar skin: one full pass per frame of colour writes.
local menu = Frame("MicroMenu")
local button = Frame("CharacterMicroButton", menu)
function button:GetObjectType() return "Button" end
for _, method in ipairs({ "SetPushed", "SetNormal", "OnEnable", "OnDisable", "HookScript" }) do
    button[method] = Noop
end
function hooksecurefunc() end
MicroMenu, MicroMenuContainer, CharacterMicroButton = menu, Frame("MicroMenuContainer"), button
assert(NS.MicroMenuSkin.Apply(menu, "micro"))
passes = 0
for step = 1, 12 do Registry.NotifyListeners("color", "microIcon" .. (step % 3)) end
Registry.NotifyListeners("appearance", "shellOpacity")
Check(passes == 0, "a colour write re-skinned the Micro Bar at once")
NextFrame()
Check(passes == 1, "a frame of colour writes re-skinned the Micro Bar " .. passes .. " times")
Registry.NotifyListeners("category", "group")
NextFrame()
Check(passes == 1, "an unrelated notification re-skinned the Micro Bar")
-- A pass queued just before combat waits for its end, then runs once.
Registry.NotifyListeners("theme", "look")
locked = true
NextFrame()
Check(passes == 1, "the Micro Bar was re-skinned in combat")
locked = false
for key, callback in pairs(deferred) do
    deferred[key] = nil
    callback()
end
Check(passes == 2, "the pass queued before combat did not run once after it")

-- The character stats fonts: one repaint per frame.
NS.CharacterDetails = { IsModern = function() return true end }
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/CharacterStats.lua"))("MSUF_Suite_Skin", NS)
local paints = 0
NS.CharacterStats.RefreshFonts = function() paints = paints + 1 end
for _ = 1, 10 do Registry.NotifyListeners("color", "muted") end
Check(paints == 0, "a colour write repainted the character stats at once")
NextFrame()
Check(paints == 1, "a frame of colour writes repainted the character stats " .. paints .. " times")

-- Blizzard's gold text: one pass over every catalogued font object per
-- frame of colour writes. Budget: 8 writes in one frame, one pass, i.e.
-- one SetTextColor per font object (was one pass per write: 8 per object).
local nativeWrites = 0
local function FontObject()
    local object = { color = { 1, 0.82, 0, 1 } }
    function object:GetObjectType() return "Font" end
    function object:GetTextColor() return unpack(self.color) end
    function object:SetTextColor(r, g, b, a)
        nativeWrites = nativeWrites + 1
        self.color = { r, g, b, a or 1 }
    end
    return object
end
local FONTS = 20
NS.BlizzardFontNames = {}
for index = 1, FONTS do
    local name = "ContractGameFont" .. index
    _G[name] = FontObject()
    NS.BlizzardFontNames[index] = name
end
local yellow = { 0.9, 0.7, 0.2, 1 }
NS.DB.enabled = true
NS.Theme = { GetColor = function() return yellow[1], yellow[2], yellow[3], yellow[4] end }
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/BlizzardYellow.lua"))("MSUF_Suite_Skin", NS)
NS.BlizzardYellow.Apply()
nativeWrites = 0
for step = 1, 8 do
    yellow[2] = 0.6 + step * 0.01
    Registry.NotifyListeners("color", "blizzardYellow")
end
Check(nativeWrites == 0, "a colour write recoloured Blizzard's gold text at once")
NextFrame()
Check(nativeWrites == FONTS, ("a frame of colour writes made %d native colour writes for %d fonts")
    :format(nativeWrites, FONTS))

NS.DB.blizzardWindowsEnabled = false
NS.BlizzardYellow.Apply()
local explicit = FontObject()
explicit.GetObjectType = function() return "FontString" end
local addonWindow = { GetRegions = function() return explicit end }
Check(_G.ContractGameFont1.color[2] == 0.82 and NS.BlizzardYellow.TrackFrame(addonWindow) == 1,
    "native windows switch prevented explicit addon text styling")
NS.BlizzardYellow.Apply()
Check(_G.ContractGameFont1.color[2] == 0.82 and explicit.color[2] == yellow[2],
    "global refresh leaked across the native and addon text scopes")

-- A visual edit can release a waiting palette and synchronously apply the same bar its color listener queued.
UnitClass = function() return "Mage", "MAGE" end
C_ClassColor = { GetClassColor = function() return { r = .25, g = .78, b = .92, a = 1 } end }
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local skin = {
        Client = { isMainline = true, isForever = flavor == "Forever" },
        IsCombatLocked = NS.IsCombatLocked, CombatGate = NS.CombatGate, Surface = NS.Surface,
        OwnedMicroBar = NS.OwnedMicroBar, MicroMenuVisual = NS.MicroMenuVisual,
        Geometry = { ShapedWindows = function() return false end, LookControlShape = function() return "square" end },
        ControlSkin = { MarkFixedButtonSpec = function(spec) return spec end },
    }
    for _, file in ipairs({ "../tools/fixtures/appearance_safety", "Core/Defaults", "Core/DefaultsLooks",
        "Core/Database", "Core/DatabaseProfiles", "Core/Registry", "Core/Theme", "Adapters/AdapterKit",
        "Adapters/MicroMenuStates", "Adapters/MicroButtonAppearance", "Adapters/MicroMenu",
        "Adapters/MicroMenuSettings", "Adapters/PaperDollChrome" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file .. ".lua"))("MSUF_Suite_Skin", skin)
    end
    skin.DB = skin.CopyValue(skin.Defaults)
    skin.AdapterKit.Ensure = function() return true end
    local bar, theme, registry = skin.MicroMenuSkin, skin.Theme, skin.Registry
    local header, fill, writes, notices = Frame("CharacterFrame"), nil, 0, 0
    function header:CreateTexture(_, layer)
        local texture = Frame()
        function texture:SetColorTexture(...)
            if layer == "BACKGROUND" then fill, writes = { ... }, writes + 1 end
        end
        return texture
    end
    registry.AddListener(header, function(_, domain, key)
        if domain == "color" and key == "microBarFill" then notices = notices + 1 end
    end)
    assert(theme.ApplyLook("midnight") and bar.ApplyPreset("forever") and bar.Apply(menu, "micro"))
    skin.PaperDollChrome.Window({}, header)
    NextFrame()
    assert(theme.SetClassColor("microIcon", true))
    NextFrame()
    layouts, visuals, writes, notices = 0, 0, 0, 0
    local otherJobs = 0
    registry.QueueJob(function() otherJobs = otherJobs + 1 end)
    local applied, reason = bar.SetOption("normalOpacity", .51)
    Check(applied and reason == "partial" and layouts == 1 and visuals == 1, flavor .. ": lost synchronous single-button pass")
    NextFrame()
    Check(layouts == 1 and visuals == 1, flavor .. ": opacity change repeated the active bar pass")
    Check(otherJobs == 1, flavor .. ": coalescing affected an unrelated registry job")
    local r, g, b, a = theme.GetColor("microBarFill")
    Check(notices == 1 and writes == 1 and fill[1] == r and fill[2] == g and fill[3] == b and fill[4] == a * .85,
        flavor .. ": coalescing lost or repeated the header update")

    registry.NotifyListeners("color", "microIcon")
    MicroMenu = Frame("Replacement")
    applied, reason = bar.SetOption("normalOpacity", .52)
    MicroMenu = menu
    Check(not applied and reason == "unexpected-root" and layouts == 1, flavor .. ": failed apply lost its result")
    NextFrame()
    Check(layouts == 2 and visuals == 2, flavor .. ": failed apply consumed the queued bar pass")
end
print("Suite skin notification coalescing: " .. checks .. " checks passed")
