local _, P = ...
-- Preview geometry and motion of the HUD page's tabs (Suite pattern v2). Data only, built on the first call:
-- Pages/HUD/HUDPreviewGeometry.lua turns it into hit targets, grips (Menu/PreviewResize.lua) and the exact
-- values; HUDPreviewTools.lua runs the motion (Menu/PreviewMotion.lua, the one throttled animation driver).
-- The Character Panel and Experience bar tabs keep theirs in Pages/CharacterPanel/CharacterPanelPreviewMeta.lua
-- and Pages/ExperienceBar/XPBarPreviewMeta.lua.
--
-- Handles(registry)[handle id] = {
--     part = the registry part it selects;
--     move = { x = key, y = key }: drag and arrow keys write them; screen = true: screen offsets (exact numbers
--         in the selection bar and "Move in Edit Mode"; the sample has no screen to drag on);
--     resize = { width = key, height = key, size = key }: grips; font = true: size is a font size (the grip
--         scales the text); layer = key: z-order; grow = the point that stays while a grip resizes (the
--         runtime anchor; "@<key>" = the anchor setting); limits = "catalog" (the rule's min/max) or the clamp
--         that applies; step = snap of the value; unit = preview units per setting unit (a number, or
--         function(button, axis): a percent of another size) }
-- Keys are catalog keys of the registry ("<module>:<rule>" on the mixed Additional displays tab).
-- Motion(registry) = { { sample =, moves =, source = "file:line" of the runtime timing, period = seconds,
--     once = true for an entrance/exit the game plays once per event: the preview replays it after a short gap
--     (HUDPreviewTools.lua Replay) } }
local Meta = {}
P.HUDPreviewMeta = Meta

-- The forces bar's width is a percent of the tracker's inner width (HUDPreviewViews.lua Forces).
local function ForcesUnit(_, axis)
    if axis ~= "x" then return 1 end
    return math.max(1, ((tonumber(P.Get("objectives", "width")) or 310) - 22) / 100)
end

local function Objectives() return {
    tracker = { part = "tracker", move = { x = "x", y = "y" }, screen = true, resize = { width = "width" }, grow = "TOPRIGHT",
        limits = "catalog", note = "height is the maximum (the tracker grows with its content up to it): a number field" },
    heading = { part = "heading", resize = { size = "titleSize" }, font = true, grow = "TOPLEFT", limits = "catalog" },
    groupHeading = { part = "groupHeadings", resize = { size = "sectionSize" }, font = true, grow = "TOPLEFT",
        limits = "catalog" },
    questTitle = { part = "questTitles", resize = { size = "entrySize" }, font = true, grow = "TOPLEFT", limits = "catalog" },
    objective = { part = "objectiveLines", resize = { size = "objectiveSize" }, font = true, grow = "TOPLEFT",
        limits = "catalog" },
    countdown = { part = "countdowns" },
    questItem = { part = "questItems",
        note = "22 px button of a quest entry, no size setting (MSUF_Suite_HUD/ObjectivesTracker.lua PaintRowWidgets)" },
    quests = { part = "regular" }, world = { part = "world" }, scenario = { part = "scenario" },
    achievements = { part = "achievements" }, collectibles = { part = "collectibles" }, zone = { part = "zoneEvents" },
    travelersLog = { part = "travelersLog" }, endeavors = { part = "endeavors" }, focused = { part = "focused" },
    campaign = { part = "campaign" }, important = { part = "important" }, complete = { part = "readyGroup" },
    bonus = { part = "bonus" }, recipes = { part = "recipes" }, mythic = { part = "mythic" },
    timerBar = { part = "mythicTimer", resize = { height = "timerBarHeight" }, grow = "TOPLEFT", limits = "catalog" },
    forcesText = { part = "mythicForcesText", resize = { size = "forcesTextSize" }, font = true, grow = "TOPLEFT",
        limits = "catalog" },
    forcesBar = { part = "mythicForcesBar", resize = { width = "forcesBarWidth", height = "forcesBarHeight" },
        grow = "TOP", unit = ForcesUnit, units = { width = "%" }, limits = "catalog",
        note = "forcesBarWidth is a percent of the tracker's inner width; the bar is centred (HUDPreviewViews.lua Forces)" },
    observedPull = { part = "observedPull" },
    bosses = { part = "mythicBosses" },
    raid = { part = "raid" },
} end

-- Each result row also carries the rows' font size (a grip on any row resizes them all).
local function Row(part) return { part = part, resize = { size = "detailSize" }, font = true, grow = "TOPLEFT", limits = "catalog" } end

-- The party table is its header row and five player rows of playerRowHeight (HUDPreviewSamples.lua Party):
-- its height grip moves every row at once.
local function PartyRows(_, axis) return axis == "y" and 6 or 1 end

local function RunSummary()
    local list = {
        card = { part = "card", move = { x = "x", y = "y" }, screen = true, resize = { width = "width" },
            grow = "@point", limits = "catalog" },
        title = { part = "summaryTitle", resize = { size = "titleSize" }, font = true, grow = "TOPLEFT", limits = "catalog" },
        accent = { part = "summaryAccent" },
        rows = Row("summaryRows"),
        party = { part = "summaryParty", resize = { height = "playerRowHeight" }, grow = "TOPLEFT", unit = PartyRows,
            limits = "catalog", note = "Mythic+ sample (Retail); the loot column keeps rows at least 28 px" },
        history = { part = "summaryHistory", note = "Previous run / Next run / Delete run of a recorded Mythic+ run" },
    }
    for _, id in ipairs({ "rowDuration", "rowBest", "rowGroupSize", "rowKills", "rowTimer", "rowDeaths", "rowPenalty",
        "rowUpgrades", "rowScore", "rowRecord" }) do list[id] = Row(id) end
    return list
end

local function Announcements() return {
    banner = { part = "banner", move = { x = "x", y = "y" }, screen = true,
        note = "the canvas (empty space); scale stays a number field (whole object); anchor is a two-way switch" },
    title = { part = "headline", move = { x = "titleOffsetX", y = "titleOffsetY" }, resize = { size = "titleSize" },
        font = true, grow = "CENTER", limits = "catalog (WriteOffset, HUDPreview.lua)" },
    subtitle = { part = "subtitle", move = { x = "subtitleOffsetX", y = "subtitleOffsetY" },
        resize = { size = "subtitleSize" }, font = true, grow = "CENTER", limits = "catalog (WriteOffset, HUDPreview.lua)" },
    artwork = { part = "artwork", note = "one target per drawn accent (ArtworkHandle); the picked one is the handle" },
    frame = { part = "frame", note = "the frame's outline mark (FrameHandles); frameThickness stays a number field" },
} end

local function QuestProgress() return {
    card = { part = "notice", move = { x = "x", y = "y" }, screen = true, resize = { width = "width" }, grow = "TOP",
        limits = "catalog", note = "runtime anchor TOP (MSUF_Suite_HUD/QuestProgress.lua:283)" },
    stripe = { part = "accent" },
    border = { part = "border", note = "the four visible card edges share this border setting" },
    label = { part = "objective", resize = { size = "textSize" }, font = true, grow = "TOPLEFT", limits = "catalog" },
    quest = { part = "questTitle", resize = { size = "questTitleSize" }, font = true, grow = "TOPLEFT", limits = "catalog" },
    count = { part = "counter", resize = { size = "countSize" }, font = true, grow = "TOPRIGHT", limits = "catalog" },
    bar = { part = "bar", resize = { height = "barHeight" }, grow = "BOTTOMLEFT", limits = "catalog" },
} end

local function AFKScreen() return {
    afk = { part = "afk" },
} end

-- Skyriding draws its own sample (MSUF_Suite_QualityOfLife/Skyriding.lua S.DrawSkyridingPreview; the HUD tab's
-- preview is Pages/HUD/HUDIndicatorPreview.lua). Bar heights stored as 0 inherit barHeight. Flight and loot
-- use their dedicated scene and exact fields in Pages/HUD/HUDFeaturePreviewTravel.lua.
local function Extras() return {
    host = { part = "skyriding", move = { x = "x", y = "y" }, screen = true, resize = { width = "width" }, grow = "@point",
        limits = "catalog", note = "scale and the default bar height (barHeight) stay controls" },
    title = { part = "skyText", resize = { size = "fontSize" }, font = true, grow = "TOPLEFT", limits = "catalog" },
    state = { part = "skyriding" },
    speed = { part = "skySpeed", resize = { height = "speedHeight" }, grow = "TOPLEFT", limits = "catalog" },
    speedText = { part = "skySpeed", move = { x = "speedTextX", y = "speedTextY" }, limits = "catalog",
        note = "exact X / Y in the selection row (no drag yet)" },
    vigor = { part = "skyVigor", resize = { height = "vigorHeight" }, grow = "TOPLEFT",
        limits = "catalog", note = "bars only (vigorDisplay 1); gemScale stays a control (the gem art's scale)" },
    wind = { part = "skyWind", resize = { height = "windHeight" }, grow = "TOPLEFT", limits = "catalog" },
    surge = { part = "skySurge", resize = { size = "surgeSize" }, grow = "TOPRIGHT", limits = "catalog",
        note = "only while surgeAutoSize is off" },
    flightTimer = { part = "flightTimer", move = { x = "x", y = "y" }, screen = true,
        resize = { width = "width" }, fields = { size = "fontSize" }, limits = "catalog" },
    flightBar = { part = "flightBar", resize = { height = "barHeight" }, limits = "catalog" },
    lootNotice = { part = "lootNotice", move = { x = "x", y = "y" }, screen = true,
        resize = { size = "scale" }, limits = "catalog" },
} end

-- The additional displays are three registries (skyriding, flightTimer, lootToastFilter): each gets the
-- handles of its own parts.
local EXTRA_PARTS = { skyriding = "skyriding skyText skySpeed skyVigor skyWind skySurge", flightTimer = "flightTimer flightBar",
    lootToastFilter = "lootNotice" }
local function OwnExtras(registry)
    return function()
        local own, parts = {}, " " .. EXTRA_PARTS[registry] .. " "
        for id, handle in pairs(Extras()) do
            if parts:find(" " .. handle.part .. " ", 1, true) then own[id] = handle end
        end
        return own
    end
end
local HANDLES = { objectives = Objectives, runSummary = RunSummary, announcements = Announcements,
    questProgress = QuestProgress, afkScreen = AFKScreen, skyriding = OwnExtras("skyriding"),
    flightTimer = OwnExtras("flightTimer"), lootToastFilter = OwnExtras("lootToastFilter") }
local built = {}

function Meta.Handles(registry)
    local list = built[registry]
    if list == nil and HANDLES[registry] then
        list = HANDLES[registry]()
        built[registry] = list
    end
    return list
end

-- What animates in the game, per tab (the driver runs only while the preview is visible and one of these
-- samples is shown; it stops on hide and in combat). The result card has nothing continuous.
local function Motion() return {
    objectives = {
        { sample = "quests", moves = "objective countdowns tick", period = 1,
            source = "MSUF_Suite_HUD/ObjectivesTracker.lua:351-377 (countdownJob, one 1 s tick while a countdown shows)" },
        { sample = "mythic mythicLate", moves = "run clock, time left, upgrade windows, timer bar fill", period = 1,
            source = "MSUF_Suite_HUD/MythicPlus.lua:603-639 (ctx:Ticker(1))" },
        { sample = "raid", moves = "pull clock", period = 1, source = "MSUF_Suite_HUD/Raid.lua:340-343 (ctx:Ticker(1))" },
    },
    questProgress = {
        { sample = "progress stack", moves = "counter steps 1, 3, 5, 6 with a 0.2 s pulse; the bar eases", period = 3,
            source = "MSUF_Suite/Core/QuestProgressArt.lua:50-54,108-112; MSUF_Suite_HUD/QuestProgress.lua:236,246" },
        { sample = "*", moves = "fade in 0.22 s, out 0.36 s after duration", once = true,
            source = "MSUF_Suite/Core/QuestProgressArt.lua:134-147" },
    },
    announcements = {
        { sample = "*", moves = "fade in 0.22 s, hold duration, fade out 0.36 s", once = true,
            source = "MSUF_Suite_HUD/Announcements.lua:31-40,120" },
    },
    afkScreen = {
        { sample = "character", moves = "slow camera orbit (the model turns)", period = 0,
            source = "MSUF_Suite_HUD/AFKScreen.lua:284-288 (MoveViewLeftStart(.035)); preview: PlayerModel:SetRotation" },
    },
    skyriding = {
        { sample = "skyriding", moves = "speed bar, Vigor recharge, Whirling Surge cooldown", period = .1,
            source = "MSUF_Suite_QualityOfLife/Skyriding.lua:8,514-533 (TICK_SECONDS OnUpdate, Tick :520)" },
    },
} end

function Meta.Motion(registry)
    built.motion = built.motion or Motion()
    return built.motion[registry]
end
