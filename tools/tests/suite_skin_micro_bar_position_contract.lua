-- The Micro Bar's saved position, from MSUF Edit Mode to the skin database:
-- the element's captured state belongs to a skin profile, not to the table
-- that holds it, so undoing a skin setting (which stores a fresh copy of the
-- same profile) leaves the older move undoable, and login, export and import
-- keep the spot the bar was dropped on.
-- Real: MSUF's undo history and Edit Mode API, the Suite core with its history
-- provider, the skin database and the Edit Mode element.
local root = assert(arg[1], "repository root required")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
local NamespaceView = assert(loadfile(host .. "/tools/tests/namespace_view.lua"))()
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end
local KEY = "external:msufsuite.skin:microbar"

local SKIN_FILES = { "Core/Bootstrap", "Core/Client", "Core/Defaults", "Core/DefaultsLooks", "Core/Database",
    "Core/DatabaseProfiles", "Core/DeflateSize", "Core/ProfileIO",
    "Adapters/OwnedMicroBarLayout", "Adapters/OwnedMicroBarEditMode" }

local function Open(flavor)
    local world = World.New(host, flavor)
    local env, suffix = world.env, world.client.tocSuffix or flavor
    local function Load(addon, path, ns)
        local ok, why = world:LoadFile(root .. "/" .. addon .. "/" .. path, addon, ns)
        assert(ok, addon .. "/" .. path .. ": " .. tostring(why))
    end
    env.MAX_BOSS_FRAMES = 5
    env.GetCursorPosition = function() return 300, 400 end
    env.SetOverrideBindingClick, env.ClearOverrideBindings = Noop, Noop
    local widget = getmetatable(env.UIParent).__index
    for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets", "SetMaxLetters",
        "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus", "HasFocus" }) do widget[name] = Noop end
    world:LoadGraph("MidnightSimpleUnitFrames",
        World.Graph(host, World.CoreTOC(suffix), "enUS", world.client.isForever and "camelot" or nil), world.core)
    env = NamespaceView(world)
    -- MSUF's own frames are not drawn here.
    local apply = world.core.ApplyService
    apply.QueueFlush, apply.Flush, apply.Quiesce = function() return true end, Noop, Noop
    env.MSUF_GlobalDB = { profiles = { Default = { general = {} } }, global = {} }
    env.MSUF_DB, env.MSUF_ActiveProfile = env.MSUF_GlobalDB.profiles.Default, "Default"
    env.InCombatLockdown = function() return false end
    env.C_AddOns = {
        GetAddOnMetadata = Noop, DoesAddOnExist = function() return false end, GetAddOnEnableState = function() return 2 end,
        IsAddOnLoaded = function(name) return name == "MidnightSimpleUnitFrames" end, GetNumAddOns = function() return 0 end,
        LoadAddOn = function() return false, "MISSING" end,
    }
    local suite = {}
    for line in World.Read(root .. "/MSUF_Suite/MSUF_Suite_Mainline.toc"):gmatch("[^\r\n]+") do
        if line:match("%S") and line:sub(1, 1) ~= "#" then
            Load("MSUF_Suite", (line:gsub("\\", "/")), suite)
        end
    end
    assert(suite.Database.Initialize(nil))
    suite.Suite.Normalize(suite.DB)
    -- Visibility and the native menu have contracts of their own.
    local NS = { AdapterKit = { ParentIs = function() return false end }, MicroMenuSkin = { active = false },
        OwnedMicroBarVisibility = { Apply = Noop, SetEditSession = Noop } }
    for _, file in ipairs(SKIN_FILES) do Load("MSUF_Suite_Skin", file .. ".lua", NS) end
    NS.L = setmetatable({}, { __index = function(_, key) return key end })
    NS.FontFaces = { "friz", "arial", "morpheus", "skurri", "sharedMedia", "custom" }
    NS.Theme = { RefreshDynamicLook = Noop }
    NS.Typography = { Restore = Noop, ApplyConfigured = Noop }
    NS.Adapters = { ApplyAll = Noop }
    NS.Registry = { RefreshAll = Noop, NotifyListeners = Noop }
    env.MSUFSuiteSkinDB, env.MapkoSkinDB, env.MidnightSkinDB = false, false, false
    NS.Database.Initialize()
    return world.core.History, env, NS
end

-- The bar itself: OwnedMicroBar.lua's placement on a frame.
local function Attach(env, NS)
    local bar = env.CreateFrame("Frame", nil, env.UIParent)
    bar:SetSize(200, 30)
    local function Place(settings)
        bar:ClearAllPoints()
        bar:SetPoint(settings.layoutPoint, env.UIParent, settings.layoutRelativePoint, settings.layoutX, settings.layoutY)
        return true
    end
    NS.OwnedMicroBarEditMode.Attach({ active = true }, bar, Place, Place)
    NS.DB.icons.microMenu.layoutMode = "owned"
    assert(NS.OwnedMicroBarEditMode.Register(), "the Micro Bar did not join MSUF Edit Mode")
    return bar
end

-- Undoing a skin setting stores a fresh copy of the same profile. The older
-- move of the Micro Bar stays undoable behind it.
local function UndoBehindSkinSetting(flavor, H, env, NS)
    local function X() return NS.DB.icons.microMenu.layoutX end
    local start, profile = X(), NS.DB
    assert(H.StartHistorySession("menu"))
    assert(env.MSUF_SetMSUFEditModeDirect(true, "player") == true)
    assert(env.MSUF_EM2.ExternalElements.Nudge(KEY, 10, 0))
    assert(env.MSUF_SetMSUFEditModeDirect(false) ~= false)
    local moved = X()
    Check(moved ~= start, flavor .. ": the move did not reach the profile")
    H.RunWithHistory("Accent color", "suite:skin.accent", function() NS.DB.theme.colors.accent[1] = 0.123 return true end)
    Check(H.Undo() and NS.DB.theme.colors.accent[1] ~= 0.123 and NS.DB ~= profile, flavor .. ": the skin setting was not undone")
    Check(H.Undo() and X() == start, flavor .. ": undoing a skin setting blocked the older Micro Bar move")
    Check(H.Redo() and X() == moved, flavor .. ": the Micro Bar move could not be redone")
    -- The state still belongs to its profile alone, whatever happens to the others.
    local api, keys = env.MSUF_EditModeAPI, { [KEY] = true }
    local state = api._CaptureHistorySnapshot(keys)
    assert(NS.Database.CreateProfile("Other", true) and NS.Database.SetActiveProfile("Other"))
    Check(not api._RestoreHistorySnapshot(state, "history", keys), flavor .. ": a move was restored into another skin profile")
    assert(NS.Database.SetActiveProfile("Default") and NS.Database.DeleteProfile("Other"))
    Check(api._RestoreHistorySnapshot(state, "history", keys), flavor .. ": deleting another skin profile blocked the Micro Bar move")
end

-- A drag ends on tenths of a unit; the saved position keeps them.
local function KeepDropSpot(flavor, env, NS, bar)
    assert(env.MSUF_SetMSUFEditModeDirect(true, "player") == true)
    assert(env.MSUF_EM2.ExternalElements.Nudge(KEY, 11.6, 40.4))
    assert(env.MSUF_SetMSUFEditModeDirect(false) ~= false)
    local _, _, _, x, y = bar:GetPoint(1)
    Check(x ~= math.floor(x) and y ~= math.floor(y), flavor .. ": the drop did not end between two units")
    local copy = NS.Database.SanitizeProfile(NS.DB).icons.microMenu
    Check(copy.layoutX == x and copy.layoutY == y, flavor .. ": an export, import or undo moved the Micro Bar")
    env.MSUFSuiteSkinDB = NS.RootDB
    local saved = NS.Database.Initialize().icons.microMenu
    Check(saved.layoutX == x and saved.layoutY == y, flavor .. ": the Micro Bar came back beside its spot after a login")
    saved.layoutX, saved.layoutY = 9000, -9000
    saved = NS.Database.Normalize(NS.DB).icons.microMenu
    Check(saved.layoutX == 4096 and saved.layoutY == -4096, flavor .. ": a position off every screen was kept")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local H, env, NS = Open(flavor)
    local bar = Attach(env, NS)
    UndoBehindSkinSetting(flavor, H, env, NS)
    KeepDropSpot(flavor, env, NS, bar)
end
print("Suite skin Micro Bar position: " .. checks .. " checks passed")
