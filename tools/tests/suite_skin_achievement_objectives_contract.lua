-- Expanded achievements on frames built like Blizzard_AchievementUI builds them (Mainline
-- Blizzard_AchievementUI.lua AchievementsObjectivesMixin): the chain icons of a progressive achievement are kept
-- in Blizzard's miniAchivements, and the criteria bars come nameless from a frame pool, so their border pieces
-- ($parentBG, $parentBorderLeft ...) have neither a global name nor a key.
-- Real AdapterKit, AdapterTextColors, LegacyWindows and LegacyWindowsAchievements.
local root = assert(arg[1], "Suite root required")
local function Noop() end

securecallfunction = function(callback, ...) return callback(...) end
InCombatLockdown = function() return false end
hooksecurefunc = function(target, method, callback)
    if type(target) == "string" then target, method, callback = _G, target, method end
    local native = target[method]
    target[method] = function(...)
        native(...)
        callback(...)
    end
end
C_Timer = { After = Noop, NewTimer = function() return { Cancel = Noop } end }

local function Region(kind, parent)
    local region = { kind = kind, parent = parent, regions = {} }
    function region:GetObjectType() return self.kind end
    function region:GetParent() return self.parent end
    function region:GetName() end
    function region:IsShown() return true end
    function region:GetRegions() return unpack(self.regions) end
    function region:CreateTexture()
        local texture = Region("Texture", self)
        self.regions[#self.regions + 1] = texture
        return texture
    end
    region.HookScript = Noop
    return region
end

local surfaces, icons, faded = {}, {}, {}
local function Fade(region)
    if region then faded[region] = true end
    return true
end
local NS = {
    IsCombatLocked = function() return false end,
    Client = { isForever = false, IsAddOnLoaded = function() return true end },
    Cosmetics = { Fade = Fade, FadeDecoration = Fade, HideDecoration = Noop, Restore = Noop, RestoreOwner = Noop,
        VisitNineSlice = Noop, FadeNineSlice = Noop },
    Surface = {
        Attach = function(target, spec)
            surfaces[target] = surfaces[target] or { spec = spec, fill = target:CreateTexture(), edge = target:CreateTexture() }
            return surfaces[target]
        end,
        SetActive = Noop, SetVisible = Noop,
    },
    ControlSkin = { ApplyButton = Noop, ApplySearchBox = Noop, ApplyPanelTab = Noop, IsApplied = Noop, DisableOwner = Noop },
    IconSkin = { Apply = function(host, _, spec) icons[host] = spec.icon return {} end, DisableOwner = Noop },
    Checkmarks = { TrackTexture = Noop, TrackButton = Noop, UntrackOwner = Noop },
    Theme = { GetColor = function() return 1, 1, 1, 1 end },
    Registry = { AddListener = Noop, GetSurface = function(target) return surfaces[target] end },
    CombatGate = { Cancel = Noop, RunOrDefer = function(_, callback) callback() return true end },
    GenericWindows = { IsCategoryEnabled = function() return true end },
    WindowActionSkin = { DisableOwner = Noop },
    BlizzardYellow = { directStates = {} },
}
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", NS)
for _, file in ipairs({ "AdapterKit", "AdapterTextColors", "LegacyWindows", "LegacyWindowsAchievements" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/" .. file .. ".lua"))("MSUF_Suite_Skin", NS)
end

AchievementFrame, AchievementFrameMetalBorderLeft = Region("Frame"), Region("Texture")
local objectives = Region("Frame", AchievementFrame)
AchievementFrameAchievementsObjectives = objectives
objectives.criterias, objectives.metas, objectives.progressBars, objectives.miniAchivements = {}, {}, {}, {}
function AchievementObjectives_DisplayProgressiveAchievement(frame)
    for index = 1, 3 do
        local mini = Region("Frame", frame)
        mini.Icon, mini.Border = mini:CreateTexture(), mini:CreateTexture()
        frame.miniAchivements[index] = mini
    end
end
local pieces, barTexture = {}, nil
function AchievementObjectives_DisplayCriteria(frame)
    if frame.progressBars[1] then return end
    local bar = Region("StatusBar", frame)
    for index = 1, 4 do pieces[index] = bar:CreateTexture() end
    barTexture, bar.Text = bar:CreateTexture(), Region("FontString", bar)
    bar.regions[#bar.regions + 1] = bar.Text
    function bar:GetStatusBarTexture() return barTexture end
    frame.progressBars[1] = bar
end
assert(NS.LegacyWindows.Apply("blizzardWindows"))

AchievementObjectives_DisplayProgressiveAchievement(objectives)
for index, mini in ipairs(objectives.miniAchivements) do
    assert(icons[mini] == mini.Icon, "chain icon " .. index .. " of a progressive achievement kept Blizzard's frame")
end

AchievementObjectives_DisplayCriteria(objectives)
local bar = objectives.progressBars[1]
local surface = assert(surfaces[bar], "a criteria bar has no track")
for index, piece in ipairs(pieces) do
    assert(faded[piece], "border piece " .. index .. " of a criteria bar stayed over the skinned track")
end
assert(not faded[barTexture] and not faded[bar.Text] and not faded[surface.fill] and not faded[surface.edge],
    "a criteria bar lost its progress, its text or its track")

print("Suite skin achievement objectives: chain icons and criteria bars passed")
