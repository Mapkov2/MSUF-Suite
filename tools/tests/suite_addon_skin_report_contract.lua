-- The addon skin status menu copies its report and the addon links through the runtime's copy dialog, loaded before or
-- by the click. The Suite and its runtime are separate tables, as in the client.
local root = assert(arg[1])
local function Noop() end
local function Widget(parent)
    return setmetatable({
        parent = parent,
        IsVisible = function() return true end,
        SetText = function(self, text) self.text = text end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
    }, { __index = function() return Noop end })
end

local function CheckScan(P, skin, buttons, entries)
    local prefs = {}
    skin.DB.addonSkins = { enabled = true, discovered = prefs }
    skin.AddonSkins.ScanWindows = function(done) done() end
    skin.AddonSkins.DiscoveredWindows = function() return { { name = "TestWindow", enabled = false } } end
    skin.AddonSkins.SetDiscovered = function(name, on) prefs[name] = on or nil return true end
    P.SkinPageKit.Change = function(_, _, _, write) return write() end
    buttons["Find open addon windows"]()
    local box = entries.TestWindow
    assert(not box.read())
    box.toggle()
    assert(box.read() and prefs.TestWindow, "scan checkbox missed opt-in")
    box.toggle()
    assert(not box.read() and not prefs.TestWindow, "scan checkbox missed opt-out")
end

local function Copies(forever, loadedBefore)
    local Suite = { Suite = {}, Registry = { profiles = 1 }, DB = {}, HostBridge = { Menu2 = function() return {} end },
        InCombat = function() return false end, Text = function(text) return text end,
        Skin = { ListWindowSkinConflicts = function() return {} end } }
    local env = setmetatable({ MSUFSuite = Suite, MSUF2 = { Widgets = {}, Theme = {} }, UIParent = Widget(), C_Timer = {},
        GetLocale = function() return "enUS" end, GetBuildInfo = function() return "12.2.0", "71569" end }, { __index = _G })
    env._G = env
    local function Load(path, namespace)
        local chunk = assert(loadfile(root .. "/" .. path .. ".lua"))
        setfenv(chunk, env)(path:match("^[^/]+"), namespace)
    end
    local runtime, edits, loaded = {}, {}, false
    local function LoadRuntime()
        Load("MSUF_Suite_Modules/Runtime", runtime)
        local S = runtime.Suite
        S.CreateFrame = function(kind, _, parent)
            local frame = Widget(parent)
            if kind == "EditBox" then edits[#edits + 1] = frame end
            return frame
        end
        S.CreateTexture, S.CreateFontString, S.SetFont = Widget, Widget, Noop
        Load("MSUF_Suite_Modules/Dialogs", runtime)
        loaded = true
        return true
    end
    Suite.Client = { isForever = forever, IsAddOnLoaded = function() return loaded end }
    env.C_AddOns = { LoadAddOn = LoadRuntime }
    if loadedBefore then LoadRuntime() end

    local P = {}
    Load("MSUF_Suite/Core/AddonSkinCatalog", Suite)
    Load("MSUF_Suite_Options/Menu/Bridge", P)
    local skin = { DB = {}, Client = { flavor = forever and "Forever" or "Mainline" }, version = "7.0",
        AddonSkins = { GetStatus = function() return "missing" end, DiscoveredWindows = function() return {} end } }
    P.SkinPageKit = { Engine = function() return skin end, Meta = Noop }
    local buttons, entries = {}, {}
    P.SkinSearchButton = function(_, _, label, _, _, _, callback)
        buttons[label] = callback
        return Widget()
    end
    local function Menu()
        return {
            CreateTitle = Noop,
            CreateCheckbox = function(_, label, read, toggle) entries[label] = { read = read, toggle = toggle } end,
            CreateButton = function(_, label, callback)
                entries[label] = callback
                return Menu()
            end,
        }
    end
    env.MenuUtil = { CreateContextMenu = function(anchor, generator) generator(anchor, Menu()) end }
    Load("MSUF_Suite_Options/Pages/Appearance/AppearanceAddons", P)
    P.SkinPageKit.AddonActions({}, Widget(), 0, 600)
    buttons["Addon skin status"]()

    CheckScan(P, skin, buttons, entries)

    local function Copied(label)
        assert(entries[label], "the status menu has no entry " .. label)()
        assert(#edits == 1 and edits[1].parent.shown, label .. " did not open the one copy window")
        return edits[1].text
    end
    local report = Copied("Copy addon skin report")
    assert(report:find("^MSUF Suite | 7%.0 | " .. skin.Client.flavor .. " 71569 | enUS\n"), "the report lost its header")
    assert(report:find("Pawn (?) — Not installed", 1, true), "the report lost an addon's status")
    assert(Copied("Pawn") == "https://www.curseforge.com/wow/addons/pawn", "the link of a missing addon was not copied")
end

for _, forever in ipairs({ false, true }) do
    Copies(forever, false)
    Copies(forever, true)
end
print("ok addon skin report and links open the copy window")
