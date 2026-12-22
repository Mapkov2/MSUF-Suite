local root = assert(arg[1])

local function Font(path, size, flags)
    local font = { path = path, size = size, flags = flags }
    function font:GetFont() return self.path, self.size, self.flags end
    function font:SetFont(nextPath, nextSize, nextFlags)
        self.path, self.size, self.flags = nextPath, nextSize, nextFlags
        return true
    end
    return font
end

local game = Font("Blizzard.ttf", 14, "OUTLINE")
local chat = Font("Chat.ttf", 12, "")
local foreign = Font("OtherAddon.ttf", 16, "")
GameFontNormal, ChatFrame1, OtherAddonFont = game, chat, foreign
NUM_CHAT_WINDOWS = 1
CommunitiesFrame, DeveloperConsole = { Chat = {} }, {}
GetFonts = function() return { "GameFontNormal", "OtherAddonFont" } end
GetLocale = function() return "enUS" end
local settle, deferred, combat = nil, {}, false
EventUtil = { ContinueAfterAllEvents = function(callback) settle = callback end }

local msufPath = "MSUF.ttf"
MSUF_GetFontPath = function() return msufPath end
local signals = {}
local NS = {
    DB = { enabled = true, typography = {
        enabled = true, followMSUF = true, face = "sharedMedia",
        sharedMediaFont = "Skin", applyChat = true, includeSpecial = true,
    } },
    BlizzardFontNames = { "GameFontNormal" },
    FontFaces = { "friz", "arial", "morpheus", "skurri", "sharedMedia", "custom" },
    Safety = {
        Public = function(value) return value ~= "secret" end,
        Call = function(object, name) return object[name](object) end,
    },
    SharedMedia = {
        FetchFont = function(name) return name == "Skin" and "Skin.ttf" or nil end,
        GetFontNames = function() return { "Skin" } end,
    },
    Client = { IsAddOnLoaded = function() return true end },
    CombatGate = { Cancel = function() end, RunOrDefer = function(key, callback)
        if combat then deferred[key] = callback return false, "combat" end
        callback()
        return true
    end },
    Registry = { NotifyListeners = function(domain, key) signals[#signals + 1] = domain .. ":" .. key end },
    CharacterDetails = { RefreshFonts = function() end },
    CharacterStats = { RefreshFonts = function() end },
    IsCombatLocked = function() return combat end,
}
local core = { Public = NS.Safety.Public }
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", core)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", core)
NS.SuiteCore = function() return core end
local typography = assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Typography.lua"))("MSUF_Suite_Skin", NS)

-- The signals sent since the last look, in order.
local function Signals()
    local sent = table.concat(signals, ",")
    signals = {}
    return sent
end

assert(typography.GetSelection() == "msuf" and typography.GetSelectionValues()[1] == "msuf")
assert(typography.ApplyConfigured())
assert(game.path == msufPath and chat.path == msufPath and foreign.path == "OtherAddon.ttf",
    "MSUF selection must reach Blizzard fonts and chat without changing another addon's font")
assert(game.size == 14 and game.flags == "OUTLINE" and chat.size == 12,
    "Blizzard's font size and outline must remain native")
assert(Signals() == "typography:face", "the first applied font was not announced once")
settle()
assert(typography.ApplyConfigured() and Signals() == "", "an unchanged font was announced again")

msufPath = "Second.ttf"
assert(typography.ApplyConfigured() and game.path == msufPath and chat.path == msufPath,
    "a changed MSUF font must reach Blizzard and chat text")
assert(Signals() == "typography:face", "a changed MSUF font reached no font listener (Escape menu buttons)")
assert(typography.SetSelection("arial") and typography.GetSelection() == "arial"
    and game.path == "Fonts\\ARIALN.TTF", "an explicit skin font must override the MSUF selection")
assert(typography.SetSelection("arial") and Signals() == "typography:selection,typography:selection",
    "a font pick must send its own signal once, also for the same font")
msufPath = "Third.ttf"
assert(typography.ApplyConfigured() and game.path == "Fonts\\ARIALN.TTF",
    "later MSUF font changes must respect the explicit skin selection")
assert(Signals() == "", "a font the skin does not follow was announced")
assert(typography.SetSelection("lsm:Skin") and game.path == "Skin.ttf"
    and NS.DB.typography.followMSUF == false,
    "a SharedMedia font selection must stop following the MSUF font")
assert(typography.SetSelection("msuf") and game.path == msufPath,
    "selecting MSUF again must restore font following")
local hostGetter, bridgeGetter = MSUF_GetFontPath, core.HostBridge.HostFontPath
MSUF_GetFontPath = nil
core.HostBridge.HostFontPath = function() return "Bridge.ttf" end
assert(typography.ApplyConfigured() and game.path == "Bridge.ttf" and chat.path == "Bridge.ttf",
    "skin typography bypassed the Suite's host font provider")
MSUF_GetFontPath, core.HostBridge.HostFontPath = hostGetter, bridgeGetter
msufPath = "secret"
assert(typography.ApplyConfigured() and game.path == "Skin.ttf",
    "an unreadable MSUF font path must fall back to the saved Skin face")

-- Each silent route tells the listeners once, when the face really changes.
msufPath = "Third.ttf"
typography.ApplyConfigured()
Signals()
combat, msufPath = true, "Fourth.ttf"
assert(not typography.ApplyConfigured() and Signals() == "", "a font waiting for combat was announced")
combat = false
for key, callback in pairs(deferred) do deferred[key] = nil callback() end
assert(game.path == "Fourth.ttf" and Signals() == "typography:face", "a font applied after combat was not announced once")
typography.Restore()
assert(typography.ApplyConfigured() and Signals() == "", "a profile switch with the same font was announced as a new one")
local setFont = game.SetFont
function game:SetFont(path, ...)
    if path == "Broken.ttf" then return false end
    return setFont(self, path, ...)
end
msufPath = "Broken.ttf"
assert(not typography.ApplyConfigured() and game.path == "Blizzard.ttf" and Signals() == "typography:face",
    "the return to Blizzard's font was not announced once")
assert(not typography.ApplyConfigured() and Signals() == "", "a font that cannot load was announced again")
local fetch = NS.SharedMedia.FetchFont
NS.SharedMedia.FetchFont = function() end
NS.DB.typography.followMSUF = false
assert(not typography.ApplyConfigured() and Signals() == "", "a missing SharedMedia font was announced")
NS.SharedMedia.FetchFont = fetch
assert(typography.ApplyConfigured() and game.path == "Skin.ttf" and Signals() == "typography:face",
    "a SharedMedia font that registered late was not announced once")

assert(typography.SetEnabled(false) and game.path == "Blizzard.ttf" and chat.path == "Chat.ttf",
    "disabling the Blizzard font override must restore original paths")
assert(Signals() == "typography:enabled", "a font setting must send its own signal once")

print("suite skin MSUF font contract ok")
