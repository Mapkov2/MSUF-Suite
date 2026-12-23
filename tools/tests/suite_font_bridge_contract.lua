local root = assert(arg[1], "repository root required")
local path, epoch = "First.ttf", 1
MSUF_FontApplyEpoch = epoch
local applied = {}
local blizzardApplies = 0
MapkoSkin = { addonName = "MSUF_Suite_Skin", DB = { enabled = true, typography = {
    enabled = true, followMSUF = true,
} }, Typography = { ApplyConfigured = function() blizzardApplies = blizzardApplies + 1 end } }
-- helper stands for a module without a font setting of its own: it draws with the MSUF font.
local S = { started = true, order = { "actionbars", "bags", "minimap", "chat", "helper" }, states = {
    actionbars = { active = true }, bags = { active = true },
    minimap = { active = false }, chat = { active = true }, helper = { active = true },
} }
function S.Apply(id) applied[#applied + 1] = id end
local NS = { Suite = S, Skin = { enabled = true }, GlobalFontPath = function() return path end,
    FontRendering = { NORMAL = 1, SLUG = 2 } }
assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", NS)
assert(MSUFSuite_ApplyFontsFromMSUF == S.ApplyGlobalFont)
MSUFSuite_ApplyFontsFromMSUF()
assert(#applied == 4 and applied[1] == "actionbars" and applied[2] == "bags" and applied[3] == "chat"
    and applied[4] == "helper", "font changes should refresh every active Suite module, and only those")
assert(blizzardApplies == 1, "MSUF font did not reach the embedded Blizzard typography engine")
MSUFSuite_ApplyFontsFromMSUF()
assert(#applied == 4 and blizzardApplies == 1,
    "an unchanged font generation should not repaint the Suite or Blizzard fonts")
path = "Second.ttf"
MSUFSuite_ApplyFontsFromMSUF()
assert(#applied == 8, "a changed MSUF font did not refresh active Suite modules")
assert(blizzardApplies == 2, "a changed MSUF font did not refresh Blizzard fonts")
MSUF_FontApplyEpoch = epoch + 1
MSUFSuite_ApplyFontsFromMSUF()
assert(#applied == 12, "MSUF's delayed font recovery did not refresh active Suite modules")
assert(blizzardApplies == 3, "MSUF's delayed font recovery did not refresh Blizzard fonts")
S.started = false
path = "Third.ttf"
MSUFSuite_ApplyFontsFromMSUF()
assert(#applied == 12, "font apply started dormant Suite modules")
S.started = true
MSUFSuite_ApplyFontsFromMSUF()
assert(#applied == 16, "a pre-start font change was incorrectly cached")
assert(blizzardApplies == 4, "a pre-start font change did not reach Blizzard fonts")
MapkoSkin.DB.typography.followMSUF = false
path = "Fourth.ttf"
MSUFSuite_ApplyFontsFromMSUF()
assert(blizzardApplies == 4, "an explicit skin font was overwritten by MSUF")
MapkoSkin.DB.typography.followMSUF = true
NS.Skin.enabled = false
path = "Fifth.ttf"
MSUFSuite_ApplyFontsFromMSUF()
assert(blizzardApplies == 4, "disabled Suite skin repainted Blizzard fonts")

-- SetStyledFont caching: repeat calls skip redundant SetFont, external direct
-- mutations invalidate via readback, and fallback fonts are never cached.
GameFontHighlightSmall = { GetFont = function() return "Native.ttf", 12, "" end }
-- The client's side of a font file: a file it has not loaded yet (cold) measures nothing.
local cold, timers = {}, {}
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay, callback } end }
local menuChanges = 0
function S.MenuChanged() menuChanges = menuChanges + 1 end
NS.FontFileApplied = function(text, file) return text.file == file end
CreateFrame = function()
    return { CreateFontString = function()
        return { Hide = function() end, SetText = function() end,
            SetFont = function(self, file) self.file = file end,
            GetStringWidth = function(self) return cold[self.file] and 0 or 80 end }
    end }
end
local setFontCalls, allowCustom = 0, true
local fs = {
    SetFont = function(self, p, sz, fl)
        setFontCalls = setFontCalls + 1
        if p == "Missing.ttf" and not allowCustom then return false end
        self.p, self.sz, self.fl = p, sz, fl
        return true
    end,
    GetFont = function(self) return self.p, self.sz, self.fl end,
    SetShadowColor = function(self, r, g, b, a) self.sr, self.sg, self.sb, self.sa = r, g, b, a end,
    GetShadowColor = function(self) return self.sr, self.sg, self.sb, self.sa end,
    SetShadowOffset = function(self, x, y) self.ox, self.oy = x, y end,
    GetShadowOffset = function(self) return self.ox, self.oy end,
}
S.SetStyledFont(fs, "Custom.ttf", 12, "OUTLINE", 1, true, 80, 2)
assert(setFontCalls == 1 and fs.p == "Custom.ttf" and fs.sz == 12, "first SetStyledFont did not apply")
S.SetStyledFont(fs, "Custom.ttf", 12, "OUTLINE", 1, true, 80, 2)
assert(setFontCalls == 1, "unchanged SetStyledFont redundantly called SetFont")
-- Direct :SetFont mutation (e.g. Nameplates CastTimeSize / ExtraButtons / SetFontObject) must miss cache.
fs:SetFont("Custom.ttf", 18, "OUTLINE")
assert(setFontCalls == 2)
S.SetStyledFont(fs, "Custom.ttf", 12, "OUTLINE", 1, true, 80, 2)
assert(setFontCalls == 3 and fs.sz == 12, "direct SetFont mutation stayed stale in SetStyledFont cache")
-- Direct :SetShadowColor / :SetShadowOffset mutation (e.g. Chat preview) must miss cache.
fs:SetShadowColor(1, 0, 0, 0.5)
S.SetStyledFont(fs, "Custom.ttf", 12, "OUTLINE", 1, true, 80, 2)
assert(setFontCalls == 4 and fs.sr == 0 and fs.sa == 0.8, "direct shadow mutation stayed stale in SetStyledFont cache")
-- Refused external font falling back to NativeFont must never cache the requested path.
allowCustom = false
S.SetStyledFont(fs, "Missing.ttf", 14, "OUTLINE", 1, false)
assert(fs.p == "Native.ttf", "refused font should fall back to NativeFont")
allowCustom = true
local beforeRetry = setFontCalls
S.SetStyledFont(fs, "Missing.ttf", 14, "OUTLINE", 1, false)
assert(setFontCalls == beforeRetry + 1 and fs.p == "Missing.ttf",
    "fallback result was cached and blocked retry once font loaded")

-- A module's own font the client has not loaded yet: the bridge looks again and, once the file measures,
-- draws every active module anew. MSUF settles its global font itself.
do
    local function Fire() return table.remove(timers, 1)[2]() end
    local before, revision = #applied, S.FontRevision
    cold["Cold.ttf"], cold[path] = true, true
    S.SetStyledFont(fs, "Cold.ttf", 12, "OUTLINE", 1, false)
    S.SetStyledFont(fs, path, 12, "OUTLINE", 1, false)
    assert(#timers == 1 and timers[1][1] == 0.3, "a cold font is looked at again, MSUF's own is not")
    Fire()
    assert(#applied == before and #timers == 1, "a font that is still cold redrew the modules")
    cold["Cold.ttf"] = nil
    Fire()
    assert(#applied == before + 4 and S.FontRevision == revision + 1 and #timers == 0 and menuChanges == 1,
        "a loaded font did not redraw the active modules and the menu once")
    S.SetStyledFont(fs, "Cold.ttf", 12, "OUTLINE", 1, false)
    assert(#timers == 0, "a settled font was watched again")
    -- A full font apply that already drew the loaded file leaves nothing to redraw.
    cold["Late.ttf"] = true
    S.SetStyledFont(fs, "Late.ttf", 12, "OUTLINE", 1, false)
    cold["Late.ttf"] = nil
    S.ApplyGlobalFont(true)
    before = #applied
    Fire()
    assert(#applied == before and #timers == 0, "a font drawn by a full apply was drawn again")
    -- A file that never loads is given up after the last look.
    cold["Never.ttf"] = true
    S.SetStyledFont(fs, "Never.ttf", 12, "OUTLINE", 1, false)
    for _ = 1, 6 do Fire() end
    assert(#timers == 0 and #applied == before, "a font that never loads kept its timer")
    S.SetStyledFont(fs, "Never.ttf", 12, "OUTLINE", 1, false)
    assert(#timers == 0, "a given-up font was watched again")

    -- The redraw reaches a text that remembers what it drew: the XP bar's line leaves the fallback once its own
    -- font has loaded, writes nothing at an unchanged layout and does not run on for a file that never loads.
    NS.ExperienceBarLayout = { SINGLE_ROW = 9, Texts = { { id = "xp", prefix = "xpText", region = "xp", point = "LEFT",
        relative = "LEFT", x = 0, y = 0 } } }
    NS.AnchorPoints, NS.HostBridge = {}, {}
    S.Text = function(text) return text end
    S.ResolveFont = function(key) return key and key .. ".ttf" end
    local writes = 0
    S.CreateFontString = function()
        return setmetatable({ SetFont = function(self, file)
            writes = writes + 1
            if cold[file] then return false end
            self.file = file
        end }, { __index = function() return function() end end })
    end
    local P = { NS = NS, Suite = S }
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Experience/ExperienceBarText.lua"))("MSUF_Suite_QualityOfLife", P)
    local view = { bar = {}, host = {}, config = { xpTextFont = "Own", width = 300 } }
    local apply = S.Apply
    S.Apply = function(id) if id == "helper" then P.ExperienceBarText.Layout(view) end end
    cold["Own.ttf"] = true
    P.ExperienceBarText.Create(view)
    P.ExperienceBarText.Layout(view)
    local text = view.xpTexts.xp.region
    assert(text.file == "Native.ttf", "a refused font did not fall back")
    cold["Own.ttf"] = nil
    Fire()
    assert(text.file == "Own.ttf", "a text kept the fallback although its own font had loaded")
    writes = 0
    P.ExperienceBarText.Layout(view)
    assert(writes == 0, "an unchanged layout wrote a font")
    view.config.xpTextFont, cold["Lost.ttf"] = "Lost", true
    P.ExperienceBarText.Layout(view)
    writes = 0
    for _ = 1, 6 do Fire() end
    P.ExperienceBarText.Layout(view)
    assert(#timers == 0 and writes == 0 and text.file == "Native.ttf", "a font that never loads was drawn again and again")
    S.Apply = apply
end

-- Blizzard's own damage numbers (Your hits in a group) take the combat text font at login.
do
    local combatText = { enabled = true, blizzardDamageFont = true, font = "" }
    local requested
    NS.HostBridge.ActiveFrameProfileName = function() return requested end
    NS.Database = { ReadProfile = function(name)
        assert(name == "Other")
        return { suite = { modules = { floatingCombatText = { enabled = true, blizzardDamageFont = true, font = "Picked" } } } }
    end }
    local refused = {}
    S.Config = function(id) assert(id == "floatingCombatText"); return combatText end
    NS.ResolveFont = function(key) if key == "Picked" then return "Picked.ttf" end end
    NS.FontFileApplied = function() return false end
    local probes = 0
    CreateFrame = function()
        return { CreateFontString = function()
            probes = probes + 1
            return { SetFont = function(_, file) return not refused[file] end }
        end }
    end
    path, DAMAGE_TEXT_FONT = "Global.ttf", "Fonts\\FRIZQT__.TTF"
    S.ApplyDamageTextFont()
    assert(DAMAGE_TEXT_FONT == "Global.ttf", "the inherited combat text font did not reach Blizzard's numbers")
    requested = "Other"
    S.ApplyDamageTextFont()
    assert(DAMAGE_TEXT_FONT == "Picked.ttf" and combatText.font ~= "Picked", "the previous character supplied the font")
    requested = nil
    combatText.font = "Picked"
    S.ApplyDamageTextFont()
    assert(DAMAGE_TEXT_FONT == "Picked.ttf" and probes == 1, "the chosen combat text font did not reach Blizzard's numbers")
    refused["Picked.ttf"], DAMAGE_TEXT_FONT = true, "Fonts\\FRIZQT__.TTF"
    S.ApplyDamageTextFont()
    assert(DAMAGE_TEXT_FONT == "Fonts\\FRIZQT__.TTF", "a refused font file replaced Blizzard's damage font")
    refused["Picked.ttf"] = nil
    for _, key in ipairs({ "blizzardDamageFont", "enabled" }) do
        combatText[key] = false
        S.ApplyDamageTextFont()
        assert(DAMAGE_TEXT_FONT == "Fonts\\FRIZQT__.TTF", key .. " off still changed Blizzard's damage font")
        combatText[key] = true
    end
end

print("suite font bridge contract ok")
