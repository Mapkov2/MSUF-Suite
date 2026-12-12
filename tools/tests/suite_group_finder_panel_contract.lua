-- Contract of the group finder panel (groupFinderTools): the client-side
-- listing rules, the one-role server filter, the lazy build, the listing
-- overlays and their cache, lockdown and secrets, Search and Reset filters.
-- Blizzard tables and rows are guarded: a field written on one fails the run.
-- The delegated Search click, the Skin look and real result data still need
-- an in-game check.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end
local spec = Support.Load(root, "MSUF_Suite", {}, "Core/Suite.lua").SuiteCatalog.groupFinderTools
local F = dofile(root .. "/tools/tests/comfort_fixture.lua")
local e = F.New(root, false)
local S, NS, P = e.S, e.NS, e.P
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Guard(t)
    return setmetatable(t, { __newindex = function(_, key) error("Blizzard table gained field " .. tostring(key), 2) end })
end

-- Catalog: the new keys are additions; the existing keys keep their defaults.
local rules = spec.rules
Check(rules.difficulty.default == 1 and rules.minimumRating.default == 0 and rules.minimumRating.step == 50
    and rules.activities.default == "" and rules.needsRole.default == false and rules.filters.default == true
    and rules.statistics.default == true and rules.scope.default == 1, "existing keys changed their defaults")
Check(rules.battleRes.default == false and rules.bloodlust.default == false and rules.needsMyClass.default == false
    and rules.listingMarks.default == true, "new keys missing or not at their defaults")
Check(spec.conflicts and spec.conflicts[1] == "PremadeGroupsFilter", "conflict with PremadeGroupsFilter lost")

-- Game fakes.
local secret, locked = e.secret, false
local roles, available = { false, false, false }, { true, true, true }
local units = { player = { "Mage", "MAGE", "NONE" } }
local members, reads, saved, searches, opened, menu = 1, 0, nil, 0, nil, nil
-- Calls the listings path must not make, and batch repaints of the rows.
local calls, repaints = { groups = 0, info = 0, roles = 0, filter = 0 }, 0
S.catalog = { groupFinderTools = spec }
function S.PublicField(info, key)
    if not S.Public(info) or type(info) ~= "table" then return nil end
    local value = info[key]
    return S.Public(value) and value or nil
end
function S.ResetKeys(id, values)
    for key, value in pairs(values) do e.modules[id].config[key] = value end
    e.modules[id]:Refresh()
    return true
end
function S.Open(id) opened = id end
function S.Confirm() end
function S.ContextMenu(owner, build)
    menu = { owner = owner, radios = {} }
    function menu:CreateRadio(text, selected, set) self.radios[#self.radios + 1] = { text = text, selected = selected, set = set } end
    build(owner, menu)
end
NS.ChatLocked = function() return locked end
local Frame = e.Frame
local function Widget(...)
    local f = Frame(...)
    f.level = 1
    for _, method in ipairs({ "SetOrientation", "SetMinMaxValues", "SetValueStep", "SetObeyStepOnDrag", "SetThumbTexture" }) do
        f[method] = function() end
    end
    function f:GetFrameLevel() return self.level end
    function f:SetFrameLevel(value) self.level = value end
    function f:EnableMouse(value) self.mouse = value end
    function f:SetTextColor(r, g, b) self.color = { r, g, b } end
    function f:SetValue(value) self.value = value; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end end
    function f:GetValue() return self.value end
    function f:IsDraggingThumb() return self.dragging == true end
    return f
end
S.CreateFrame, S.CreateTexture, S.CreateFontString = Widget, Widget, Widget
GameTooltip = { lines = {} }
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:SetText(text) self.lines[1] = text end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
function GameTooltip:Show() end
function GameTooltip:Hide() end
bit = bit or { bor = function(a, b) return a + b end }
Enum = { LFGListFilter = { PvE = 4, CurrentSeason = 64 } }
GROUP_FINDER_CATEGORY_ID_DUNGEONS, LE_PARTY_CATEGORY_HOME = 2, 1
GameRulesUtil = { IsPlayerAtEffectiveMaxLevel = function() return true end }
GetLFGRoles = function() calls.roles = calls.roles + 1; return false, roles[1], roles[2], roles[3] end
GetNumGroupMembers = function() return members end
UnitClass = function(unit) local u = units[unit]; if u then return u[1], u[2] end end
UnitGroupRolesAssigned = function(unit) local u = units[unit]; return u and u[3] or "NONE" end
C_ChallengeMode = { GetDungeonScoreRarityColor = function() return Guard({ r = .1, g = .2, b = .3 }) end,
    GetOverallDungeonScore = function() return 2437 end }
local native = Guard({ generalPlaystyle2 = true, futureField = 77, minimumRating = 0 })
local listings = {
    [1] = { info = { leaderOverallDungeonScore = 2500, numMembers = 3 },
        counts = { TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 1,
            classesByRole = { TANK = { DRUID = 1 }, HEALER = {}, DAMAGER = { MAGE = 1, ROGUE = 1 } } } },
    [2] = { info = { leaderOverallDungeonScore = 1800, numMembers = 2 },
        counts = { TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0,
            classesByRole = { TANK = {}, HEALER = {}, DAMAGER = { WARRIOR = 1, ROGUE = 1 } } } },
    -- A member without a role is in no class list, and one count is secret.
    [3] = { info = { numMembers = 2 },
        counts = { TANK_REMAINING = secret, HEALER_REMAINING = 1, DAMAGER_REMAINING = 2,
            classesByRole = { TANK = {}, HEALER = {}, DAMAGER = { WARRIOR = 1 } } } },
    [4] = { info = secret, counts = secret },
}
for _, listing in pairs(listings) do
    if listing.info ~= secret then
        for _, list in pairs(listing.counts.classesByRole) do Guard(list) end
        Guard(listing.counts.classesByRole); Guard(listing.info); Guard(listing.counts)
    end
end
C_LFGList = {
    GetSearchResultInfo = function(id) reads = reads + 1; return listings[id] and listings[id].info end,
    GetSearchResultMemberCounts = function(id) return listings[id] and listings[id].counts end,
    GetAvailableRoles = function() return available[1], available[2], available[3] end,
    GetAdvancedFilter = function() calls.filter = calls.filter + 1; return saved or native end,
    SaveAdvancedFilter = function(data) saved = Guard(data) end,
    GetAvailableActivityGroups = function(category, flags)
        calls.groups = calls.groups + 1
        assert(category == 2 and flags == 68, "dungeon list must be Blizzard's current season list")
        return { 7, 8, secret }
    end,
    GetActivityGroupInfo = function(id) calls.info = calls.info + 1; return id == 8 and secret or "Dungeon " .. id end,
    GetApplications = function() return {} end,
}
LFGListSearchPanel_DoSearch = function() searches = searches + 1 end
local rows = {}
for id = 1, 4 do rows[id] = Guard({ resultID = id, isApplication = false, GetFrameLevel = function() return 5 end }) end
rows[5] = Guard({ GetFrameLevel = function() return 5 end })
local panel = Frame()
panel.shown = false
panel.ScrollBox = Guard({ ForEachFrame = function(_, fn) repaints = repaints + 1; for _, row in ipairs(rows) do fn(row) end end })
panel.RefreshButton, panel.results, panel.searching = Guard(Frame()), { 1, 2, 3, 4 }, false
Guard(panel)
local hooks = {}
hooksecurefunc = function(name, fn)
    Check(name == "LFGListSearchPanel_SetCategory" or name == "LFGListSearchPanel_DoSearch"
        or name == "LFGListSearchEntry_Update", "unexpected hook " .. name)
    hooks[name] = fn
end

-- Pure rules.
for _, name in ipairs({ "GroupFinderStatistics", "GroupFinderFilters", "GroupFinderRules", "GroupFinderResultData",
    "GroupFinderResultRows", "GroupFinderPanel", "GroupFinderTools" }) do
    e:Load("MSUF_Suite_QualityOfLife/Group/" .. name .. ".lua")
end
local Rules, Filters, Data = P.GroupFinderRules, P.GroupFinderFilters, P.GroupFinderResultData
Check(Rules.Brings({ MAGE = 1 }, false, "bloodlust") == true and Rules.Brings({ WARRIOR = 1 }, true, "battleRes") == false
    and Rules.Brings({ WARRIOR = 1 }, false, "battleRes") == nil, "brings: present, absent from a full list, unknown")
local solo = { size = 1, roles = { TANK = true, DAMAGER = true } }
Check(Rules.Room({ TANK = 0, HEALER = 1, DAMAGER = 0 }, solo) == false, "solo: no seat for any of my roles")
Check(Rules.Room({ TANK = 0, HEALER = 0, DAMAGER = 1 }, solo) == true, "solo: one of several roles has a seat")
Check(Rules.Room({ TANK = 0, HEALER = 1, DAMAGER = 0 }, { size = 1, roles = {} }) == nil, "solo without picked roles judges nothing")
Check(Rules.Room(nil, solo) == nil, "unreadable seats judge nothing")
local party = { size = 3, need = { TANK = 1, HEALER = 0, DAMAGER = 1 } }
Check(Rules.Room({ TANK = 1, HEALER = 1, DAMAGER = 1 }, party) == true, "party fits")
Check(Rules.Room({ TANK = 0, HEALER = 1, DAMAGER = 2 }, party) == false, "party: a role needs more seats than are open")
Check(Rules.Room({ TANK = 1, HEALER = 0, DAMAGER = 1 }, party) == false, "party: a member without a role still needs a seat")
local me = { size = 1, roles = {}, need = {}, brings = { battleRes = true } }
Check(not Rules.Fails(nil, { battleRes = true }, me), "an unreadable listing never fails")
Check(not Rules.Fails({ classes = { WARRIOR = 1 }, complete = true }, { battleRes = true }, me),
    "my party already brings a battle res")
me.brings.battleRes = false
Check(Rules.Fails({ classes = { WARRIOR = 1 }, complete = true }, { battleRes = true }, me)
    and not Rules.Fails({ classes = { WARRIOR = 1 }, complete = false }, { battleRes = true }, me),
    "a battle res is judged only on a full class list")

-- Lifecycle: hooks at enable, nothing built and nothing read while hidden.
LFGListFrame = nil
local m = e:Start("groupFinderTools", { enabled = true, filters = true, statistics = true, scope = 1, difficulty = 5,
    minimumRating = 0, activities = "7", needsRole = false, hasTank = false, hasHealer = false, battleRes = false,
    bloodlust = false, needsMyClass = false, listingMarks = true })
Check(not m.frame and not next(hooks), "nothing can attach before the group finder loads")
LFGListFrame = Guard({ SearchPanel = panel, CategorySelection = Guard({ selectedCategory = 2 }) })
e:Emit(m, "ADDON_LOADED"); e:Flush()
Check(hooks.LFGListSearchEntry_Update and not m.frame, "hooks attach, the panel waits for the first show")
Check(not m.context.events.LFG_LIST_SEARCH_RESULTS_RECEIVED and not m.context.events.PLAYER_REGEN_DISABLED,
    "no group finder events while the panel is closed")
hooks.LFGListSearchEntry_Update(rows[1]); hooks.LFGListSearchPanel_DoSearch(panel)
Check(reads == 0 and Filters.searched == nil, "hooks run nothing while the panel is hidden")

-- First show builds the panel and paints the rows once per listing.
panel.shown = true; panel.scripts.OnShow(panel); e:Flush()
local Panel = P.GroupFinderPanel
Check(m.frame and m.frame.shown and m.context.events.LFG_LIST_SEARCH_RESULTS_RECEIVED, "first show builds and listens")
Check(#Panel.chips == 1 and Panel.chips[1].label.text == "Dungeon 7", "only readable season dungeons get a button")
Check(Panel.toggles[6].label.text == "No other Mage", "the class toggle names my class")
Check(reads == 4, "one read per listing")
local function Overlay(row)
    for _, f in ipairs(e.frames) do if f.parent == row and f.veil then return f end end
end
local one, two = Overlay(rows[1]), Overlay(rows[2])
Check(one and one.shown and one.score.text == 2500 and one.score.color[3] == .3, "leader score in the game's colour")
Check(one.battleRes.shown and one.bloodlust.shown and not two.battleRes.shown, "marks only for a class that brings it")
Check(not one.veil.shown and not two.veil.shown and not Panel.count.shown, "no rule on: nothing dimmed, no count")
Check(one.mouse == false and one.level == 13, "overlay above the row and mouse-transparent")
local three = Overlay(rows[3])
Check(three.shown and not three.score.shown and not three.battleRes.shown, "unknown data shows no mark")
Check(not Overlay(rows[4]) and not Overlay(rows[5]), "unreadable listings and other rows stay bare")
m.job:Request(); e:Flush()
Check(reads == 4, "a repaint reuses the cached reads")
Check(not m.context.events.ADDON_LOADED, "a completed attach stops observing addon loads")
LFGListFrame.CategorySelection.selectedCategory = 3; hooks.LFGListSearchPanel_SetCategory(panel); e:Flush()
Check(not Panel.body.shown and m.reason.shown and not one.shown, "other categories: a reason, no controls and no marks")
LFGListFrame.CategorySelection.selectedCategory = 2; hooks.LFGListSearchPanel_SetCategory(panel); e:Flush()
Check(Panel.body.shown and not m.reason.shown and one.shown, "the dungeon search brings the controls back")
GameRulesUtil.IsPlayerAtEffectiveMaxLevel = function() return false end; e:Emit(m, "PLAYER_LEVEL_UP"); e:Flush()
Check(not Panel.body.shown and m.reason.shown, "below maximum level: a reason")
GameRulesUtil.IsPlayerAtEffectiveMaxLevel = function() return true end
e:Combat(true); e:Emit(m, "PLAYER_REGEN_DISABLED"); e:Flush()
Check(not Panel.body.shown and m.reason.shown, "in combat: a reason")
e:Combat(false); e:Emit(m, "PLAYER_REGEN_ENABLED"); e:Flush()
Check(Panel.body.shown and m.frame.height > 300, "after combat the controls return")

-- Listings path: result events repaint the rows and the match line only.
local heights, setHeight = 0, m.frame.SetHeight
function m.frame:SetHeight(value) heights = heights + 1; setHeight(self, value) end
local function Zero() for key in pairs(calls) do calls[key] = 0 end; heights, repaints = 0, 0 end
Zero()
for _ = 1, 10 do e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2) end
e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); e:Flush()
Check(calls.groups == 0 and calls.info == 0 and calls.roles == 0 and calls.filter == 0,
    "a listing change reads no dungeon list, roles or filter")
Check(heights == 0 and repaints == 1, "result events inside one window give one rows repaint and no layout")
Zero(); S.Set("groupFinderTools", "listingMarks", true); e:Flush()
Check(heights == 1 and repaints == 1 and calls.roles > 0 and calls.groups == 0, "a setting change redraws the whole panel")
panel.scripts.OnHide(panel); panel.scripts.OnShow(panel); e:Flush()
Check(calls.groups == 1, "the season list is read once per show")

-- The slider keeps a drag through a redraw.
Panel.slider.dragging = true; Panel.slider:SetValue(1900); m.job:Request(); e:Flush()
Check(Panel.slider.value == 1900 and Panel.score.text == "Minimum leader score: 1900", "a redraw left the dragged thumb alone")
Panel.slider.dragging = false; Panel.slider:SetValue(0)

-- A score of 0 is no score.
listings[2].info.leaderOverallDungeonScore = 0; e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2); e:Flush()
Check(two.shown and not two.score.shown, "a leader score of 0 shows no text")
listings[2].info.leaderOverallDungeonScore = 1800; e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2); e:Flush()

-- Client-side rules repaint at once and count matches.
local function Toggle(key)
    for _, chip in ipairs(Panel.toggles) do if chip.key == key then chip.scripts.OnClick(chip) end end
    e:Flush()
end
local height = m.frame.height
Toggle("battleRes")
Check(m.frame.height == height, "the match line has its own reserved row")
Check(m.config.battleRes and two.veil.shown and not one.veil.shown and not three.veil.shown, "battle res dims a full group without one")
Check(Panel.count.shown and Panel.count.text == "3 of 4 groups match", "match count while a local rule is on")
Toggle("battleRes"); Toggle("bloodlust")
Check(not two.veil.shown, "my own Bloodlust class keeps groups without one")
units.player = { "Warrior", "WARRIOR", "NONE" }; e:Emit(m, "GROUP_ROSTER_UPDATE"); e:Flush()
Check(two.veil.shown and not three.veil.shown, "without my Bloodlust a full group without one is dimmed")
Toggle("bloodlust")

-- Room for me: one role goes to the server, several are judged locally.
roles = { true, false, true }; e:Emit(m, "LFG_ROLE_UPDATE")
Toggle("needsRole")
Check(saved and not saved.needsTank and not saved.needsDamage and not saved.needsHealer, "several roles are not sent")
Check(not one.veil.shown and two.veil.shown, "several roles: a seat for any of them")
roles = { false, true, false }; e:Emit(m, "LFG_ROLE_UPDATE"); Filters.Apply(); e:Flush()
Check(saved.needsHealer and not saved.needsTank and not saved.needsDamage, "one role is sent as before")
Check(not two.veil.shown, "the healer seat is free")
members, units.party1 = 2, { "Druid", "DRUID", "TANK" }; e:Emit(m, "GROUP_ROSTER_UPDATE"); e:Flush()
Check(one.veil.shown and two.veil.shown and not three.veil.shown, "party: every member needs a seat for their role")
Toggle("needsRole"); members, units.party1 = 1, nil; e:Emit(m, "GROUP_ROSTER_UPDATE"); e:Flush()

-- Cache cleared per search and per updated listing.
reads = 0; e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2); e:Flush()
Check(reads == 1, "an updated listing is read again alone")
reads = 0; e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); e:Flush()
Check(reads == 4, "new results are read again")
hooks.LFGListSearchPanel_DoSearch(panel)
Check(next(Data.cache) == nil and Filters.searched, "a search clears the cache and records the filter it used")

-- Lockdown and secrets show nothing.
locked = true; reads = 0; m.job:Request(); e:Flush()
Check(not one.shown and not two.shown and reads == 0, "lockdown hides every mark and reads nothing")
locked = false; listings[1].info = secret; e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); e:Flush()
Check(not one.shown and two.shown, "a secret listing shows nothing")
listings[1].info = Guard({ leaderOverallDungeonScore = secret, numMembers = 3 }); listings[1].counts = secret
Toggle("battleRes"); e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); e:Flush()
Check(one.shown and not one.score.shown and not one.veil.shown and not one.battleRes.shown, "secret fields never dim or mark")
Toggle("battleRes")
m.config.listingMarks = false; m:Refresh(); e:Flush()
Check(not two.score.shown and two.shown, "the listing setting hides score and marks")
m.config.listingMarks = true; m:Refresh(); e:Flush()

-- Server-side changes wait for a search; Search saves first, then clicks Blizzard's button.
Check(Panel.search.text == "Search" and not Panel.pending.shown, "nothing pending after a search")
Toggle("hasTank")
Check(saved.hasTank and Panel.search.text == "Search to apply" and Panel.pending.shown, "a server-side change is pending")
Panel.search.scripts.PreClick(Panel.search)
Check(Panel.search.attrs.type == "click" and Panel.search.attrs.clickbutton == panel.RefreshButton and searches == 0,
    "Search delegates to Blizzard's refresh button and never searches itself")
hooks.LFGListSearchPanel_DoSearch(panel); e:Flush()
Check(Panel.search.text == "Search", "the search used the filter")
e:Combat(true); Panel.search.scripts.PreClick(Panel.search); e:Combat(false)
LFGListFrame.CategorySelection.selectedCategory = 3; Panel.search.scripts.PreClick(Panel.search)
Check(Panel.search.attrs.type == nil, "outside a dungeon search Search does nothing")
LFGListFrame.CategorySelection.selectedCategory = 2

-- Score, difficulty, dungeons, class.
Panel.slider:SetValue(1730); Panel.slider.scripts.OnMouseUp(Panel.slider); e:Flush()
Check(m.config.minimumRating == 1750 and saved.minimumRating == 1750, "the slider stores on release, on its step")
Check(Panel.score.text == "Minimum leader score: 1750", "the label carries the value")
for _, button in ipairs(Panel.buttons) do if button.text == "My score" then button.scripts.OnClick(button) end end
Check(m.config.minimumRating == 2400, "My score rounds my score down to the step")
Panel.difficulty.scripts.OnClick(Panel.difficulty); menu.radios[2].set(); e:Flush()
Check(m.config.difficulty == 2 and saved.difficultyNormal and not saved.difficultyMythicPlus, "difficulty from the menu")
Panel.chips[1].scripts.OnClick(Panel.chips[1])
Check(m.config.activities == "" and #saved.activities == 0, "a picked dungeon toggles off")
Toggle("needsMyClass")
Check(saved.needsMyClass == true and saved.futureField == 77 and saved.generalPlaystyle2, "no other of my class is sent")
Panel.toggles[1].scripts.OnEnter(Panel.toggles[1])
Check(GameTooltip.lines[1] == "Has tank" and GameTooltip.lines[2], "every toggle explains itself")

-- Reset filters clears every panel filter and keeps the statistics.
m.config.scope, m.config.bloodlust, m.config.activities = 3, true, "7"
for _, button in ipairs(Panel.buttons) do if button.text == "Reset filters" then button.scripts.OnClick(button) end end
for _, key in ipairs(Panel.KEYS) do Check(m.config[key] == rules[key].default, "reset kept " .. key) end
Check(m.config.scope == 3 and m.config.statistics and m.config.listingMarks, "reset keeps statistics and display")
Check(#Panel.KEYS == 9, "every filter key is reset")

-- Closing stops everything; disabling clears the marks.
panel.shown = false; panel.scripts.OnHide(panel)
Check(not m.context.events.LFG_LIST_SEARCH_RESULTS_RECEIVED and not m.context.events.GROUP_ROSTER_UPDATE, "closed: no events")
reads = 0; hooks.LFGListSearchEntry_Update(rows[1]); hooks.LFGListSearchPanel_SetCategory(panel)
Check(reads == 0, "closed: hooks return at once")
m.active = false; m:Disable()
Check(not two.shown, "disable hides the marks")
print(("group finder panel: %d checks passed"):format(checks))
