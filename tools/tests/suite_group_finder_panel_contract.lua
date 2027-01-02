-- Contract of the group finder panel (groupFinderTools): the client-side
-- listing rules, the one-role server filter, the lazy build, the listing
-- overlays and their cache, lockdown and secrets, Search and Reset filters.
-- Blizzard tables and rows are guarded: a field written on one fails the run.
-- The look: label contrast in every palette and state, the panel's own
-- controls, its height. The Skin, through the real bridge and Skin geometry:
-- the frame's shell, the controls' shape, the hook, the cold path. The
-- filter controls: a click that moves the server-side filter searches through
-- Blizzard's refresh button, others write nothing; Has tank / Has healer step
-- aside for my own seat; Reset clears; a failed search and the opening search;
-- the alignment beside Blizzard's window and the tooltips. The delegated
-- clicks, real fonts, real masks and slices and real result data still need
-- an in-game check.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end
local core = Support.Load(root, "MSUF_Suite", {}, "Core/Suite.lua")
local spec = core.SuiteCatalog.groupFinderTools
-- The five looks, Class Style once per class colour through the Suite's own class preset.
local looks = { core.QoLVisualStyles[1], core.QoLVisualStyles[2], core.QoLVisualStyles[3], core.QoLVisualStyles[4] }
for _, class in ipairs({ { "WARRIOR", .78, .61, .43 }, { "PALADIN", .96, .55, .73 }, { "HUNTER", .67, .83, .45 },
    { "ROGUE", 1, .96, .41 }, { "PRIEST", 1, 1, 1 }, { "DEATHKNIGHT", .77, .12, .23 }, { "SHAMAN", 0, .44, .87 },
    { "MAGE", .25, .78, .92 }, { "WARLOCK", .53, .53, .93 }, { "MONK", 0, 1, .6 }, { "DRUID", 1, .49, .04 },
    { "DEMONHUNTER", .64, .19, .79 }, { "EVOKER", .2, .58, .5 } }) do
    MSUF_NS = {}
    UnitClass = function() return class[1], class[1] end
    C_ClassColor = { GetClassColor = function() return { r = class[2], g = class[3], b = class[4] } end }
    local ns = Support.Load(root, "MSUF_Suite", {}, "Core/Catalog/QualityOfLife.lua")
    ns.SuiteLooks.RefreshClassColor()
    looks[#looks + 1] = ns.QoLVisualStyles[5]
    looks[#looks].name = class[1]
end
C_ClassColor = nil
local F = dofile(root .. "/tools/tests/comfort_fixture.lua")
local e = F.New(root, false)
local S, NS, P = e.S, e.NS, e.P
NS.Safety.HideOwnedTooltip = core.Safety.HideOwnedTooltip
Support.IconSampling(root, S)
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Guard(t)
    return setmetatable(t, { __newindex = function(_, key) error("Blizzard table gained field " .. tostring(key), 2) end })
end

-- Catalog: the six group filters start on; the other keys keep their defaults.
local rules = spec.rules
Check(rules.difficulty.default == 1 and rules.minimumRating.default == 0 and rules.minimumRating.step == 50
    and rules.activities.default == "" and rules.filters.default == true and rules.statistics.default == true
    and rules.scope.default == 1 and rules.listingMarks.default == true, "existing keys changed their defaults")
for _, key in ipairs({ "needsRole", "hasTank", "hasHealer", "battleRes", "bloodlust", "needsMyClass" }) do
    Check(rules[key].default == true, key .. " does not start on")
end
Check(spec.conflicts and spec.conflicts[1] == "PremadeGroupsFilter", "conflict with PremadeGroupsFilter lost")
Check(rules.hideDeclined and rules.hideDeclined.default == false, "hiding declined groups must be opt-in")

-- Game fakes.
local secret, locked = e.secret, false
local roles, available = { false, false, false }, { true, true, true }
local units = { player = { "Mage", "MAGE", "NONE" } }
-- writes: attribute writes on the panel's own buttons; refreshed: clicks handed to Blizzard's refresh button.
local members, reads, saved, searches, opened, writes, refreshed = 1, 0, nil, 0, nil, 0, 0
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
local asked
function S.Confirm(_, data) asked = data end
NS.ChatLocked = function() return locked end
local Frame = e.Frame
-- Edges(region, across): a region's edges from the panel's top left (below).
local Edges
-- Widgets keep their anchors, sizes, font size and paint, so the layout and the
-- colours can be measured.
local function Widget(...)
    local f = Frame(...)
    f.level, f.points = 1, {}
    for _, method in ipairs({ "SetOrientation", "SetMinMaxValues", "SetValueStep", "SetObeyStepOnDrag", "SetThumbTexture",
        "SetTexCoord" }) do
        f[method] = function() end
    end
    function f:GetFrameLevel() return self.level end
    function f:SetFrameLevel(value) self.level = value end
    function f:EnableMouse(value) self.mouse = value end
    function f:SetTextColor(r, g, b) self.color = { r, g, b } end
    function f:SetValue(value) self.value = value; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end end
    function f:GetValue() return self.value end
    function f:IsDraggingThumb() return self.dragging == true end
    function f:SetPoint(point, rel, relPoint, x, y)
        if type(rel) ~= "table" then rel, relPoint, x, y = self.parent, point, rel, relPoint end
        self.points[point] = { rel, relPoint or point, x or 0, y or 0 }
    end
    function f:SetAllPoints(rel) self.points = { TOPLEFT = { rel, "TOPLEFT", 0, 0 }, BOTTOMRIGHT = { rel, "BOTTOMRIGHT", 0, 0 } } end
    function f:ClearAllPoints() self.points = {} end
    function f:SetWordWrap(value) self.wrap = value end
    -- Measured text: six pixels a character, a wrapped text two lines.
    function f:GetUnboundedStringWidth() return 6 * #tostring(self.text) end
    function f:GetStringHeight() return 2 * self.size + 2 end
    function f:SetPushedTexture(texture) self.pushed = texture end
    function f:SetAtlas(atlas) self.atlas = atlas end
    function f:SetVertexColor(r, g, b, a) self.vertex = { r, g, b, a or 1 } end
    function f:GetHeight() return self.height end
    function f:SetWidth(value) self.width = value end
    function f:GetEffectiveScale() return self.scale or 1 end
    function f:GetTop() return (Edges(self)) end
    local setAttribute = f.SetAttribute
    function f:SetAttribute(key, value) writes = writes + 1; setAttribute(self, key, value) end
    -- The Skin's sliced shape assets and masks.
    function f:SetTexture(asset) self.asset = asset end
    function f:SetTexCoord(l, r, t, b) self.crop = l == .08 and r == .92 and t == .08 and b == .92 end
    function f:SetSnapToPixelGrid(snap) self.snap = snap end
    function f:SetTexelSnappingBias(bias) self.bias = bias end
    function f:ClearTextureSlice() self.margins = nil end
    function f:SetTextureSliceMargins(...) self.margins = { ... } end
    function f:SetTextureSliceMode() end
    function f:CreateMaskTexture() return Widget("MaskTexture", nil, self) end
    function f:AddMaskTexture(mask) self.mask = mask end
    function f:RemoveMaskTexture(mask) if self.mask == mask then self.mask = nil end end
    return f
end
local function Region(parent, name, layer)
    local region = Widget("Region", name, parent)
    region.layer = layer
    return region
end
S.CreateFrame, S.CreateTexture, S.CreateFontString = Widget, Region, Region
function S.SetFont(region, _, size) region.size = size end
-- A colour texture replaces a shape asset.
function S.QoLColor(region, hex, alpha) region.paint, region.asset = { hex, alpha }, nil end
function S.PlaceEdges(edges, _, width, r, g, b)
    for _, edge in ipairs(edges) do edge.shown, edge.color = width > 0, { r, g, b } end
end
S.RGB = core.RGB
local look = 1
function S.QoLStyle() return looks[look] end
GetClassAtlas = function(class) return "classicon-" .. class:lower() end
GameTooltip = { lines = {}, scale = 1 }
function GameTooltip:SetOwner(owner, anchor) self.owner, self.anchor, self.lines, self.point = owner, anchor, {}, nil end
function GameTooltip:SetPoint(...) self.point = { ... } end
function GameTooltip:GetEffectiveScale() return self.scale end
function GameTooltip:SetText(text) self.lines[1] = text end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
function GameTooltip:Show() end
function GameTooltip:Hide() self.owner = nil end
function GameTooltip:IsOwned(owner) return self.owner == owner end
bit = bit or { bor = function(a, b) return a + b end }
Enum = { LFGListFilter = { PvE = 4, CurrentSeason = 64 }, UITextureSliceMode = { Stretched = 1 } }
GROUP_FINDER_CATEGORY_ID_DUNGEONS, LE_PARTY_CATEGORY_HOME = 2, 1
GameRulesUtil = { IsPlayerAtEffectiveMaxLevel = function() return true end }
-- The Suite's Skin bridge (MSUF_Suite/Integrations/MapkoSkin.lua) over the real
-- Skin geometry (asset paths, slice margins) and appearance safety. The engine
-- counts as loaded once a check sets _G.MapkoSkin; its appearance API carries
-- the bridge's real hook. Every bridge call is counted.
local engine = { addonName = "MSUF_Suite_Skin", path = "", Client = { isForever = false } }
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", engine)
engine.DB = engine.CopyValue(engine.Defaults)
-- No look: the look's control shape (Geometry.LookControlShape) is the Skin default.
engine.LookPresets = {}
for _, file in ipairs({ "Rendering/Geometry.lua", "../tools/fixtures/appearance_safety.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", engine)
end
local appearance = { OnAppearanceChanged = function() end }
function engine.GetAPI() return appearance end
NS.Client.IsAddOnLoaded = function() return false end
assert(loadfile(root .. "/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite", NS)
-- STYLE > Shapes: the real ShapeArt getters (WindowFor, ControlFor) over the resolver kept square.
Support.SquareShape(root, NS)
local Skin, used = NS.Skin, {}
for name, fn in pairs(Skin) do
    if type(fn) == "function" then
        used[name] = 0
        Skin[name] = function(...) used[name] = used[name] + 1; return fn(...) end
    end
end
local function Used()
    local count = 0
    for _, calls in pairs(used) do count = count + calls end
    return count
end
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
hooksecurefunc = function(name, fn, post)
    if name == appearance then
        local base = appearance[fn]
        appearance[fn] = function(...) base(...); post(...) end
        return
    end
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
-- A region's two edges from the frame's top left: top and bottom (down is
-- negative) or, across, left and right.
function Edges(region, across)
    local near, far, offset, size, sign = "TOP", "BOTTOM", 4, "height", -1
    if across then near, far, offset, size, sign = "LEFT", "RIGHT", 3, "width", 1 end
    if region == m.frame then return 0, sign * m.frame[size] end
    local first, second, middle
    for point, anchor in pairs(region.points) do
        local a, b = Edges(anchor[1], across)
        local at = (anchor[2]:find(near) and a or anchor[2]:find(far) and b or (a + b) / 2) + anchor[offset]
        if point:find(near) then first = at elseif point:find(far) then second = at else middle = at end
    end
    local extent = region[size] or across and region:GetUnboundedStringWidth() or region.wrap and region:GetStringHeight()
        or region.size
    if first and second then return first, second end
    if first or second then return first or second - sign * extent, second or first + sign * extent end
    return middle - sign * extent / 2, middle + sign * extent / 2
end
LFGListFrame = Guard({ SearchPanel = panel, CategorySelection = Guard({ selectedCategory = 2 }) })
PVEFrame = Guard(Frame())
e:Emit(m, "ADDON_LOADED"); e:Flush()
Check(hooks.LFGListSearchEntry_Update and not m.frame, "hooks attach, the panel waits for the first show")
Check(not m.context.events.LFG_LIST_SEARCH_RESULTS_RECEIVED and not m.context.events.PLAYER_REGEN_DISABLED,
    "no group finder events while the panel is closed")
-- The search that opens the panel runs before it shows: the category hook
-- saves the dungeon filter for it (out of combat, dungeons only) and the
-- search records it; nothing else runs while the panel is hidden. My party is
-- read fresh: roster events are not observed while closed.
m.config.minimumRating, m.config.hasTank, Data.me = 1500, true, { covers = { TANK = true } }
hooks.LFGListSearchPanel_SetCategory(panel, 3)
e:Combat(true); hooks.LFGListSearchPanel_SetCategory(panel, 2); e:Combat(false)
Check(saved == nil, "another category or combat saved the dungeon filter")
hooks.LFGListSearchPanel_SetCategory(panel, 2)
Check(saved and saved.minimumRating == 1500 and saved.hasTank == true and saved.futureField == 77,
    "the opening search lacks the saved filter or read a stale party")
hooks.LFGListSearchEntry_Update(rows[1]); hooks.LFGListSearchPanel_DoSearch(panel)
Check(reads == 0 and Filters.searched == Filters.Wanted(m.config), "the opening search did not record its filter")

-- First show builds the panel and paints the rows once per listing.
panel.shown = true; panel.scripts.OnShow(panel); e:Flush()
local Panel = P.GroupFinderPanel
Check(m.frame and m.frame.shown and m.context.events.LFG_LIST_SEARCH_RESULTS_RECEIVED, "first show builds and listens")
Check(#Panel.chips == 1 and Panel.chips[1].label.text == "Dungeon 7", "only readable season dungeons get a button")
Check(Panel.toggles[6].label.text == "No other Mage", "the class toggle names my class")
Check(reads == 4, "one read per listing")
Check(Panel.search.label.text == "Search", "the panel opened on a search that already used its filter")
m.config.hasTank = false
local G = Panel.GRID
local anchor = m.frame.points.TOPLEFT
Check(anchor[1] == PVEFrame and anchor[2] == "TOPRIGHT" and anchor[3] == G.outer and anchor[4] == 0,
    "the panel's top is not flush with Blizzard's window, one gap beside it")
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
Check(Panel.slider.value == 1900 and Panel.score.text == 1900, "a redraw left the dragged thumb alone")
Panel.slider.dragging = false; Panel.slider:SetValue(0)

-- A score of 0 is no score.
listings[2].info.leaderOverallDungeonScore = 0; e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2); e:Flush()
Check(two.shown and not two.score.shown, "a leader score of 0 shows no text")
listings[2].info.leaderOverallDungeonScore = 1800; e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2); e:Flush()

-- A hardware click: PreClick, then the action template (type "click" clicks
-- Blizzard's refresh button, which searches) or OnClick, then PostClick.
local function Click(control)
    local scripts = control.scripts
    if scripts.PreClick then scripts.PreClick(control) end
    if control.template == "InsecureActionButtonTemplate" and control.attrs.type == "click" then
        Check(control.attrs.clickbutton == panel.RefreshButton, "the hand-off is not Blizzard's refresh button")
        refreshed = refreshed + 1
        hooks.LFGListSearchPanel_DoSearch(panel)
    elseif scripts.OnClick then scripts.OnClick(control) end
    if scripts.PostClick then scripts.PostClick(control) end
    e:Flush()
end
local function Chip(key)
    for _, chip in ipairs(Panel.toggles) do if chip.key == key then return chip end end
end
local function Toggle(key) Click(Chip(key)) end

-- Client-side rules repaint at once and count matches.
local height = m.frame.height
Toggle("battleRes")
Check(m.frame.height == height, "the match line never moves the layout")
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
m.config.listingMarks = false
hooks.LFGListSearchEntry_Update(rows[2])
Check(not two.shown and not one.shown, "the first idle hook left other listing overlays visible")
m:Refresh(); e:Flush()
Check(not two.shown and not one.shown, "idle listing marks without active local rules kept empty overlays shown")
Toggle("battleRes"); e:Flush()
Check(not two.score.shown and two.shown, "the listing setting hides score and marks while keeping filter veils")
Toggle("battleRes"); e:Flush()
-- Statistics-only mode (filters off, listingMarks off) must do zero listing reads or overlay work.
do
    local prevFilters = m.config.filters
    m.config.filters = false; m:Refresh(); e:Flush()
    Check(not one.shown and not two.shown, "statistics-only mode left row overlays visible")
    reads = 0
    local beforeRepaints, createdFrames = repaints, 0
    local origCreateFrame = S.CreateFrame
    S.CreateFrame = function(...)
        createdFrames = createdFrames + 1
        return origCreateFrame(...)
    end
    local hide, show, visibilityWrites = two.Hide, two.Show, 0
    two.Hide = function(self)
        visibilityWrites = visibilityWrites + 1
        hide(self)
    end
    two.Show = function(self)
        visibilityWrites = visibilityWrites + 1
        show(self)
    end
    local freshRow = Guard({ resultID = 2, isApplication = false, GetFrameLevel = function() return 5 end })
    for _ = 1, 20 do
        e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2)
        e:Flush()
        hooks.LFGListSearchEntry_Update(freshRow)
        hooks.LFGListSearchEntry_Update(rows[2])
    end
    e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); e:Flush()
    S.CreateFrame = origCreateFrame
    two.Hide, two.Show = hide, show
    Check(visibilityWrites == 0, "statistics-only mode kept writing visibility on a pooled row")
    Check(reads == 0 and createdFrames == 0 and repaints == beforeRepaints,
        "statistics-only mode read listings, traversed rows, or built empty row overlays")
    -- Re-enabling marks reads fresh invalidated listing data.
    local oldScore = listings[2].info.leaderOverallDungeonScore
    listings[2].info = Guard({ leaderOverallDungeonScore = 3150, numMembers = 3 })
    m.config.filters = prevFilters
    m.config.listingMarks = true; m:Refresh(); e:Flush()
    Check(two.shown and two.score.shown and two.score.text == 3150,
        "re-enabling listing marks after idle period missed updated listing data")
    listings[2].info = Guard({ leaderOverallDungeonScore = oldScore, numMembers = 3 })
    e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); e:Flush()
end

-- The slider waits for Search; Search saves first, then clicks Blizzard's button.
Check(Panel.search.label.text == "Search", "nothing pending after a search")
Panel.slider:SetValue(1730); Panel.slider.scripts.OnMouseUp(Panel.slider); e:Flush()
Check(m.config.minimumRating == 1750 and saved.minimumRating == 1750 and Panel.score.text == 1750,
    "the slider stores on release, on its step, its value beside the caption")
Check(Panel.search.label.text == "Search to apply", "the slider's change is not pending")
Panel.search.scripts.PreClick(Panel.search)
Check(Panel.search.attrs.type == "click" and Panel.search.attrs.clickbutton == panel.RefreshButton and searches == 0,
    "Search delegates to Blizzard's refresh button and never searches itself")
hooks.LFGListSearchPanel_DoSearch(panel); e:Flush()
Check(Panel.search.label.text == "Search", "the search used the filter")
e:Combat(true); Panel.search.scripts.PreClick(Panel.search); e:Combat(false)
LFGListFrame.CategorySelection.selectedCategory = 3; Panel.search.scripts.PreClick(Panel.search)
Check(Panel.search.attrs.type == nil, "outside a dungeon search Search does nothing")
LFGListFrame.CategorySelection.selectedCategory = 2

-- A filter click that moves the server-side filter searches in the same click
-- through Blizzard's refresh button; one that does not writes no attribute.
-- The hand-off never outlives the click.
local function Find(label)
    for _, control in ipairs(Panel.controls) do if control.label.text == label then return control end end
end
local function Searches(control, expected, what)
    local before, attributes = refreshed, writes
    Click(control)
    Check(refreshed - before == (expected and 1 or 0) and (writes > attributes) == expected, what)
    Check(control.attrs.type == nil and control.attrs.clickbutton == nil, what .. ": the hand-off stayed")
end
local mine, resetFilters = Find("My score"), Find("Reset filters")
Searches(mine, true, "My score does not search")
Check(m.config.minimumRating == 2400 and Panel.search.label.text == "Search", "My score rounds my score down to the step")
Searches(mine, false, "the same score searched again")
Panel.slider:SetValue(1730); Panel.slider.scripts.OnMouseUp(Panel.slider); e:Flush()
Searches(mine, false, "My score searched for the score the last search used")
Check(Panel.search.label.text == "Search", "the score the last search used is pending")
Click(Panel.difficulty)
Check(Panel.list.shown and Panel.list.points.BOTTOMLEFT[1] == Panel.difficulty, "the difficulty list did not open above its control")
Check(Panel.list.fill.paint[2] == 1, "the difficulty list lets the controls under it show through")
Searches(Panel.rows[2], true, "a difficulty pick does not search")
Check(m.config.difficulty == 2 and saved.difficultyNormal and not saved.difficultyMythicPlus and not Panel.list.shown,
    "the pick did not store the difficulty or close the list")
Click(Panel.difficulty); Searches(Panel.rows[2], false, "the same difficulty searched again")
-- The list closes with the search panel and with the controls, without an OnHide
-- script of its own; the search panel's OnHide (it has none) goes through the
-- safe hook: both would run inside Blizzard's hide of the window and taint it.
Check(NS.Safety.followed.OnHide == panel and not Panel.list.scripts.OnHide,
    "an OnHide handler of ours runs inside Blizzard's hide of the search panel")
local hoveredChip = Panel.chips[1]
hoveredChip.scripts.OnEnter(hoveredChip)
GameTooltip.owner = panel
hoveredChip.scripts.OnLeave(hoveredChip)
Check(GameTooltip.owner == panel, "filter closed another tooltip")
hoveredChip.scripts.OnEnter(hoveredChip)
Click(Panel.difficulty); panel.scripts.OnHide(panel)
Check(not GameTooltip.owner, "closing the panel kept a filter tooltip")
Check(not Panel.list.shown, "closing the search panel left the difficulty list open")
panel.scripts.OnShow(panel); e:Flush()
Click(Panel.difficulty); e:Combat(true); e:Emit(m, "PLAYER_REGEN_DISABLED"); e:Flush()
Check(not Panel.list.shown, "combat left the difficulty list open")
e:Combat(false); e:Emit(m, "PLAYER_REGEN_ENABLED"); e:Flush()
Searches(Panel.chips[1], true, "a dungeon chip does not search")
Check(m.config.activities == "" and #saved.activities == 0, "a picked dungeon toggles off")
Searches(Chip("needsMyClass"), true, "the class filter does not search")
Check(saved.needsMyClass == true and saved.futureField == 77 and saved.generalPlaystyle2, "no other of my class is sent")
for _, key in ipairs({ "battleRes", "bloodlust" }) do
    local mark, filter = one[key], Chip(key).icon
    Check(mark.crop and filter.crop and mark.snap == nil and filter.snap == nil
        and mark.bias == nil and filter.bias == nil, "inconsistent spell artwork for "..key)
end
Searches(Chip("battleRes"), false, "a local rule searched")
Searches(Chip("battleRes"), false, "a local rule searched")
roles = { true, false, true }; e:Emit(m, "LFG_ROLE_UPDATE")
Searches(Chip("needsRole"), false, "Room for me with several roles searched")
Searches(Chip("needsRole"), false, "Room for me with several roles searched")

-- Has tank and Has healer step aside while I sign up for that seat (solo) or
-- my party holds it: Blizzard ANDs them with my own seat. The chip stays
-- selected and its tooltip says so.
local function Sends(tank, healer, what)
    e:Emit(m, "LFG_ROLE_UPDATE"); Filters.Apply()
    Check(saved.hasTank == tank and saved.hasHealer == healer, what)
end
m.config.hasTank, m.config.hasHealer = true, true
roles = { true, false, false }; Sends(false, true, "solo tank: Has tank was sent")
roles = { false, true, false }; Sends(true, false, "solo healer: Has healer was sent")
roles = { true, false, true }; Sends(false, true, "tank and damage ticked: Has tank was sent")
available[1] = false; Sends(true, true, "a tank role I cannot play stepped aside")
available[1], roles = true, { false, false, true }
members, units.party1 = 2, { "Druid", "DRUID", "TANK" }; Sends(false, true, "a party with a tank: Has tank was sent")
members, units.party1 = 1, nil; Sends(true, true, "solo damage: a filter stepped aside")
roles = { true, false, false }; Sends(false, true, "solo tank: Has tank was sent")
hooks.LFGListSearchPanel_DoSearch(panel); e:Flush()
Searches(Chip("hasTank"), false, "Has tank searched while I sign up as a tank")
Check(not m.config.hasTank and not Chip("hasTank").selected, "the click did not store Has tank")
Searches(Chip("hasTank"), false, "Has tank searched while I sign up as a tank")
Check(Chip("hasTank").selected, "a stepped-aside filter no longer shows selected")
Chip("hasTank").scripts.OnEnter(Chip("hasTank"))
Check(GameTooltip.lines[1] == "Has tank" and GameTooltip.lines[2]
    and GameTooltip.lines[3] == "Ignored while you sign up as a tank or your party already has one.",
    "the tooltip does not say when Has tank steps aside")

-- A failed search used no filter: "Search to apply" returns, a local rule
-- still never searches, a filter change does.
roles = { false, false, true }; e:Emit(m, "LFG_ROLE_UPDATE"); Filters.Apply(); hooks.LFGListSearchPanel_DoSearch(panel); e:Flush()
Check(Panel.search.label.text == "Search", "the search before the failure is pending")
e:Emit(m, "LFG_LIST_SEARCH_FAILED"); e:Flush()
Check(Panel.search.label.text == "Search to apply", "a failed search looks applied")
Searches(Chip("bloodlust"), false, "a local rule searched after a failure")
roles = { true, false, true }; e:Emit(m, "LFG_ROLE_UPDATE")
Searches(Chip("needsRole"), false, "a click that moved no server-side filter searched after a failure")
Searches(Chip("needsRole"), false, "a click that moved no server-side filter searched after a failure")
roles = { false, false, true }; e:Emit(m, "LFG_ROLE_UPDATE")
Searches(Chip("hasHealer"), true, "a filter change after a failure did not search")
Check(Panel.search.label.text == "Search", "the search after the failure was not recorded")

-- In combat a filter click stores nothing, writes no attribute and searches nothing.
local activities = m.config.activities
e:Combat(true); Searches(Panel.chips[1], false, "a click in combat searched"); e:Combat(false)
Check(m.config.activities == activities, "a click in combat stored a filter")
LFGListFrame.CategorySelection.selectedCategory = 3
Searches(Panel.chips[1], false, "a click outside a dungeon search searched")
Searches(Panel.chips[1], false, "a click outside a dungeon search searched")
LFGListFrame.CategorySelection.selectedCategory = 2; e:Flush()

-- Reset filters clears: the six switches off, every dungeon, no score and the
-- default difficulty; the statistics and the display stay.
m.config.scope, m.config.activities, m.config.difficulty, m.config.minimumRating = 3, "7", 4, 2000
for _, chip in ipairs(Panel.toggles) do m.config[chip.key] = true end
Filters.Apply(); hooks.LFGListSearchPanel_DoSearch(panel)
Searches(resetFilters, true, "Reset filters does not search")
for _, chip in ipairs(Panel.toggles) do Check(m.config[chip.key] == false, "Reset filters left " .. chip.key .. " on") end
Check(m.config.activities == "" and m.config.minimumRating == 0 and m.config.difficulty == rules.difficulty.default,
    "Reset filters kept a dungeon, a score or a difficulty")
Check(m.config.scope == 3 and m.config.statistics and m.config.listingMarks, "reset keeps statistics and display")
Searches(resetFilters, false, "a second reset searched")

-- The panel draws its own controls (the Skin restyles Blizzard's button
-- template); Search stays the secure click delegate.
for _, f in ipairs(e.frames) do Check(f.template ~= "UIPanelButtonTemplate", "a control uses Blizzard's button template") end
Check(Panel.search.template == "InsecureActionButtonTemplate" and Panel.search.scripts.PreClick
    and Panel.search.attrs.useOnKeyDown == false and not Panel.search.scripts.OnClick, "Search is no longer the click delegate")
-- Every control that can move the server-side filter is an action template
-- delegate that searches on release; the two local rules stay plain buttons.
for _, control in ipairs({ Panel.chips[1], Panel.rows[1], Panel.rows[5], mine, resetFilters, Chip("hasTank"),
    Chip("hasHealer"), Chip("needsRole"), Chip("needsMyClass") }) do
    Check(control.template == "InsecureActionButtonTemplate" and control.scripts.PreClick and control.scripts.PostClick
        and not control.scripts.OnClick and control.attrs.useOnKeyDown == false, "a filter control is not a delegate")
end
Check(not Chip("battleRes").template and Chip("bloodlust").scripts.OnClick and not Chip("bloodlust").scripts.PreClick,
    "a local rule became a delegate")

-- Height: the frame ends one inset below the lowest thing it draws, for every
-- set of sections.
local function Drawn(region)
    if not region.layer or region == m.back or not next(region.points) then return false end
    while region ~= m.frame do
        if not region or not region.shown then return false end
        region = region.parent
    end
    return true
end
local function Lowest()
    local low = 0
    for _, region in ipairs(e.frames) do
        if Drawn(region) then low = math.min(low, select(2, Edges(region))) end
    end
    return low
end
for _, set in ipairs({ { true, true, 2 }, { true, false, 2 }, { true, true, 3 }, { true, false, 3 }, { false, true, 2 } }) do
    m.config.filters, m.config.statistics, LFGListFrame.CategorySelection.selectedCategory = set[1], set[2], set[3]
    m.job:Request(); e:Flush()
    Check(m.frame.shown and m.frame.height == G.inset - Lowest(), "the frame is not as tall as its content")
end
for _, cell in ipairs(m.cells) do Check(cell.text == 0 and Panel.texts[cell] == "muted", "a zero count is not quiet") end

-- Contrast: every label at least 4.5:1 against what is under it, in every
-- look (Class Style in every class colour) and every state. The panel's own
-- fill is taken over a black and a white world; the hover layer covers a
-- label on the button itself, the press layer sits under it.
local function Linear(v) return v <= .03928 and v / 12.92 or ((v + .055) / 1.055) ^ 2.4 end
local function Luminance(c) return .2126 * Linear(c[1]) + .7152 * Linear(c[2]) + .0722 * Linear(c[3]) + .05 end
-- What a region shows: its colour texture, or a shape asset in its vertex colour.
local function Ink(region)
    if region.asset then return region.vertex end
    local r, g, b = S.RGB(region.paint[1])
    return { r, g, b, region.paint[2] }
end
local function Over(ink, under)
    local a = ink[4]
    return { ink[1] * a + under[1] * (1 - a), ink[2] * a + under[2] * (1 - a), ink[3] * a + under[3] * (1 - a) }
end
local lowest, worst = 99, nil
local function Contrast(text, under, what)
    local p, q = Luminance(text), Luminance(under)
    local ratio = math.max(p, q) / math.min(p, q)
    if ratio < lowest then lowest, worst = ratio, what end
    Check(ratio >= 4.5, ("%s: contrast %.2f"):format(what, ratio))
end
local function Proof(back, name)
    for _, control in ipairs(Panel.controls) do
        local hover, label, what = Ink(control.hover), control.label.color, name .. " " .. control.kind
        local fill = Over(Ink(control.fill), back)
        local pressed, hovered = Over(Ink(control.press), fill), label
        if control.label.parent == control then hovered = Over(hover, label) end
        Check(control.pushed == control.press and control.hover.layer == "HIGHLIGHT", "a control has no hover or pressed look")
        Contrast(label, fill, what)
        Contrast(hovered, Over(hover, fill), what .. " hover")
        Contrast(label, pressed, what .. " pressed")
        Contrast(hovered, Over(hover, pressed), what .. " pressed hover")
    end
    for region, token in pairs(Panel.texts) do
        if region.shown then Contrast(region.color, back, name .. " " .. token .. " text") end
    end
end
local function Accent(control, style)
    local ink, r, g, b = Ink(control.fill), S.RGB(style.accent)
    return ink[1] == r and ink[2] == g and ink[3] == b and ink[4] > .5
end
-- Every look, every chip state, over a black and a white world; Search is the
-- one accent-filled control.
local function ProveLooks(shape)
    local accents = 0
    for index in ipairs(looks) do
        look = index
        m.job:Request(); e:Flush()
        local name = (looks[index].name or "look " .. index) .. shape
        for _, selected in ipairs({ false, true }) do
            for _, chip in ipairs(Panel.toggles) do chip.selected = selected end
            Panel.chips[1].selected = selected
            Panel.Paint(looks[index])
            for _, world in ipairs({ { 0, 0, 0 }, { 1, 1, 1 } }) do
                Proof(Over(Ink(m.back), world), name .. (selected and " selected" or ""))
            end
        end
        for _, control in ipairs(Panel.controls) do if Accent(control, looks[index]) then accents = accents + 1 end end
    end
    Check(accents == #looks and Accent(Panel.search, looks[#looks]), "Search is not the one accent-filled control")
end
ProveLooks("")
print(("lowest label contrast %.2f (%s)"):format(lowest, worst))

-- Skin. Absent so far (no engine loaded): the frame and every control keep
-- the square look in plain colour textures.
local SHAPES, R4, PILL = "Media\\Shapes\\", { 9.5, 9.5, 9.5, 9.5 }, { 10, 0, 10, 0 }
local function Border(color, style)
    local r, g, b = core.RGB(style.border)
    return color ~= nil and color[1] == r and color[2] == g and color[3] == b
end
local function White(vertex)
    return vertex == nil or vertex[1] == 1 and vertex[2] == 1 and vertex[3] == 1 and vertex[4] == 1
end
local function Square(style)
    for _, edge in ipairs(m.edges) do if not (edge.shown and Border(edge.color, style)) then return false end end
    for _, control in ipairs(Panel.controls) do
        for _, region in ipairs({ control.fill, control.hover, control.press }) do
            if control.shape or region.asset or region.margins or not White(region.vertex) then return false end
        end
        if control.ring and control.ring.shown then return false end
    end
    local list = Panel.list
    if list.shape or list.fill.asset or not list.edges[1].shown or list.ring.shown then return false end
    return not m.back.mask and not (m.outline and m.outline.shown)
end
-- Both sections shown, one chip selected and the others not.
m.config.filters, m.config.statistics, m.config.hasTank = true, true, true
look = 1; m:Refresh(); e:Flush()
local search, preClick, unhooked = Panel.search, Panel.search.scripts.PreClick, appearance.OnAppearanceChanged
Check(Panel.toggles[1].selected and not Panel.toggles[2].selected and not Panel.chips[1].selected, "no mixed chip states")
Check(Square(looks[1]) and not m.mask and not m.outline, "without the Skin the panel changed")
local function Inks()
    local out = {}
    for i, control in ipairs(Panel.controls) do out[i] = { Ink(control.fill), Ink(control.hover), Ink(control.press) } end
    return out
end
local function SameInks(a, b)
    for i, set in ipairs(a) do
        for j, ink in ipairs(set) do
            for k = 1, 4 do if math.abs(ink[k] - b[i][j][k]) > 1e-9 then return false end end
        end
    end
    return true
end
local squareInks = Inks()
local function Shaped(region, asset, margins)
    local got = region.margins
    return region.asset == SHAPES .. asset and got ~= nil and got[1] == margins[1] and got[2] == margins[2]
        and got[3] == margins[3] and got[4] == margins[4]
end
local function OnDisk(asset)
    local file = io.open(root .. "/MSUF_Suite_Skin/Media/Shapes/" .. asset, "rb")
    if file then file:close() end
    return file ~= nil
end
-- The frame in a Skin shell: its fill clipped to it, the square lines gone,
-- the shell's 1 px edge as the outline in the look's border colour.
local function Framed(stem, margin, style)
    for _, edge in ipairs(m.edges) do if edge.shown then return false end end
    local mask, outline, margins = m.mask and m.mask.mask, m.outline, { margin, margin, margin, margin }
    return mask ~= nil and m.mask.active and m.back.mask == mask and Shaped(mask, stem .. "_fill.png", margins)
        and outline.shown and Shaped(outline, stem .. "_edge1.png", margins) and Border(outline.vertex, style)
        and OnDisk(stem .. "_fill.png") and OnDisk(stem .. "_edge1.png")
end
-- Every control in the Skin's control shape: fill, hover and press take it;
-- a chip's frame is the shape's 1 px edge, shown only while it is selected.
-- The difficulty list's backing takes it with its edge as the border.
local function Controls(stem, margins)
    local fill, list = stem .. "_fill.png", Panel.list
    if not (Shaped(list.fill, fill, margins) and Shaped(list.ring, stem .. "_edge1.png", margins) and list.ring.shown
        and not list.edges[1].shown) then return false end
    for _, control in ipairs(Panel.controls) do
        if not (control.shape and Shaped(control.fill, fill, margins) and Shaped(control.hover, fill, margins)
            and Shaped(control.press, fill, margins)) then return false end
        if control.edges then
            for _, edge in ipairs(control.edges) do if edge.shown then return false end end
            if not Shaped(control.ring, stem .. "_edge1.png", margins) or control.ring.shown ~= (control.selected == true) then
                return false
            end
        end
    end
    return OnDisk(fill) and OnDisk(stem .. "_edge1.png")
end
local function Painted(style)
    return Panel.search.fill.vertex ~= nil and Accent(Panel.search, style)
end
-- The Skin on (its windows switch, the factory profile: round windows off,
-- round controls) with its corner radius at 12: Blizzard's group finder
-- window keeps its 8 px shell and its buttons their 4 px corners
-- (Adapters/CommonArt.lua SHELL_SPEC, BUTTON_SPEC), so the panel does too.
-- In combat an implicitly protected frame refuses the mask: the frame stays
-- square, the controls take their shape (they need no new region but a
-- chip's frame) and are painted before any redraw; the next refresh shapes
-- the frame.
_G.MapkoSkin, Skin.enabled, engine.DB.geometry.radius = engine, true, 12
m.frame.IsProtected = function() return true, false end
e:Combat(true); m:Refresh(); e:Combat(false)
Check(Painted(looks[1]), "shaped controls wait for a redraw for their colours")
e:Flush()
Check(not m.mask and m.edges[1].shown and not m.outline and Controls("round_r4", R4), "a refused mask: the panel half shaped")
m.frame.IsProtected = nil
m:Refresh(); e:Flush()
-- Round windows off, Blizzard's group finder window shows the family's 8 px
-- corners; so does the frame.
Check(Framed("continuous_r8", 9.5, looks[1]), "the frame sits square beside the Skin's rounded window")
Check(Controls("round_r4", R4) and SameInks(squareInks, Inks()), "the controls lost their shape or their colours")
Check(appearance.OnAppearanceChanged ~= unhooked, "the bridge did not hook the Skin's appearance changes")
-- A cold path: a redraw calls nothing on the bridge; a reopen or a refresh
-- with the same shapes applies none again.
local calls = Used()
m.job:Request(); e:Flush()
Check(Used() == calls, "a redraw called the Skin bridge")
local work = used.ShapeOwnedTexture + used.MaskOwnedWindow
panel.scripts.OnHide(panel); panel.scripts.OnShow(panel); e:Flush(); m:Refresh(); e:Flush()
Check(used.ShapeOwnedTexture + used.MaskOwnedWindow == work and Framed("continuous_r8", 9.5, looks[1]),
    "an unchanged shape was applied again")
-- The group finder's own Shape (target "groupFinder"): Square draws the frame and its controls square, with no
-- Skin corner, Rounded takes the window and control strengths, Like everything the shell again.
local shapes, own, revision = NS.Shape, nil, 0
local follows = { shapes.Family, shapes.IsExplicit, shapes.Revision, shapes.Size }
shapes.Family = function() return own or "square" end
shapes.IsExplicit = function() return own ~= nil end
shapes.Revision = function() return revision end
local function Own(family)
    own, revision = family, revision + 1
    m:Refresh(); e:Flush()
end
Own("square")
Check(m.edges[1].shown and not m.mask.active and not m.outline.shown and Square(looks[1]),
    "its own Square kept the shell or a Skin control corner")
Own("rounded")
Check(Framed("continuous_r8", 9.5, looks[1]) and Controls("round_r4", R4), "rounded step 2 should use 8 px")
-- The shared square fixture supplies step 2. SuiteWindowRadius uses step 3 for 16 px.
shapes.Size = function() return 3 end
Own("rounded")
Check(Framed("continuous_r16", 19.5, looks[1]) and Controls("round_r6", R4), "its own Rounded did not shape the panel")
shapes.Size = function() return 5 end
Own("rounded")
Check(Framed("continuous_r24", 27.5, looks[1]) and Controls("pill_h20", PILL), "Strong did not fully round the controls")
shapes.Size = function() return 3 end
Own("rounded")
-- A Suite ring for a thicker border takes the Skin's 2 px edge of the same shape.
Skin.ShapeOwnedTexture(m.outline, m.shape, 2)
Check(Shaped(m.outline, "continuous_r16_edge2.png", { 19.5, 19.5, 19.5, 19.5 }) and OnDisk("continuous_r16_edge2.png"),
    "a 2 px ring did not take the Skin's 2 px edge")
Skin.ShapeOwnedTexture(m.outline, m.shape, true)
Own(nil)
Check(Framed("continuous_r8", 9.5, looks[1]) and Controls("round_r4", R4), "Like everything did not bring the shell back")
shapes.Family, shapes.IsExplicit, shapes.Revision, shapes.Size = unpack(follows)
-- A setting reaches the open panel only through the bridge's appearance hook
-- (it applies the module, so Refresh runs): never by polling or a redraw.
local applied, geometry = 0, engine.DB.geometry
S.started, S.states = true, { groupFinderTools = { active = true } }
function S.Apply(id) applied = applied + 1; e.modules[id]:Refresh() end
function S.ApplyAll() S.Apply("groupFinderTools") end
geometry.controlShape = "pill"
m.job:Request(); e:Flush(); appearance:OnAppearanceChanged("color", "accent")
Check(applied == 0 and Controls("round_r4", R4), "a redraw or a colour change reshaped the controls")
appearance:OnAppearanceChanged("geometry", "controlShape"); e:Flush()
Check(applied == 1 and Controls("pill_h20", PILL) and SameInks(squareInks, Inks()), "a new control shape did not reach the panel")
ProveLooks(" pill")
look = 1; m:Refresh(); e:Flush()
geometry.roundWindows, geometry.windowRadius = true, 16
appearance:OnAppearanceChanged("geometry", "roundWindows"); e:Flush()
Check(Framed("continuous_r16", 19.5, looks[1]), "round windows did not reach the open panel")
geometry.windowRadius = 24
appearance:OnAppearanceChanged("geometry", "windowRadius"); e:Flush()
Check(Framed("continuous_r24", 27.5, looks[1]), "a new window radius did not reach the open panel")
geometry.family = "squircle"
appearance:OnAppearanceChanged("geometry", "family"); e:Flush()
Check(applied == 4 and Framed("squircle_r24", 27.5, looks[1]) and Controls("pill_h20", PILL), "a new family did not reach the panel")
-- A change missed while closed is taken on the next show, by a dungeon chip
-- that show creates too; a new look recolours the outline.
local seasonGroups, groupName = C_LFGList.GetAvailableActivityGroups, C_LFGList.GetActivityGroupInfo
C_LFGList.GetAvailableActivityGroups = function() return { 7, 9 } end
C_LFGList.GetActivityGroupInfo = function(id) return "Dungeon " .. id end
panel.scripts.OnHide(panel); geometry.controlShape = "continuous"; panel.scripts.OnShow(panel); e:Flush()
Check(#Panel.chips == 2 and Controls("continuous_r4", R4), "a control shape missed while closed is not taken on show")
C_LFGList.GetAvailableActivityGroups, C_LFGList.GetActivityGroupInfo = seasonGroups, groupName
look = 2; m:Refresh(); e:Flush()
Check(Framed("squircle_r24", 27.5, looks[2]), "the outline kept the old look")
Check(Panel.search == search and search.template == "InsecureActionButtonTemplate" and search.scripts.PreClick == preClick
    and not search.scripts.OnClick and search.attrs.useOnKeyDown == false, "the Skin changed the Search delegate")
-- The Skin off (the Suite's switch applies every module again) or its engine
-- gone: the square look returns in plain colour textures.
Check(Skin.SetEnabled(false) == true, "the Skin switch refused")
e:Flush()
Check(Square(looks[2]) and not m.mask.active, "turning the Skin off left a Skin shape")
Skin.SetEnabled(true)
Check(Painted(looks[2]), "controls shaped again wait for a redraw for their colours")
e:Flush()
Check(Framed("squircle_r24", 27.5, looks[2]) and Controls("continuous_r4", R4), "turning the Skin on again left the panel square")
_G.MapkoSkin = nil; m:Refresh(); e:Flush()
Check(Square(looks[2]) and not m.mask.active, "without the Skin engine the panel kept a Skin shape")

-- Alignment. Blizzard's window is PVEFrame, 563 x 428 in 12.1.7 and 12.2.0
-- (PVEFrame.xml; the Skin's shell covers exactly it): with eight dungeons and
-- the statistics the panel is as tall, top and bottom flush; with less it is
-- shorter. Fonts stay at 10 or more, chips at 18 or more.
local WINDOW = 428
C_LFGList.GetAvailableActivityGroups = function() return { 1, 2, 3, 4, 5, 6, 7, 8 } end
C_LFGList.GetActivityGroupInfo = function(id) return "Dungeon " .. id end
m.config.filters, m.config.statistics, LFGListFrame.CategorySelection.selectedCategory = true, true, 2
panel.scripts.OnHide(panel); panel.scripts.OnShow(panel); e:Flush()
Check(m.frame.height == WINDOW and m.frame.height == G.inset - Lowest(),
    ("eight dungeons and the statistics: the panel is %d high, the window %d"):format(m.frame.height, WINDOW))
m.config.statistics = false; m.job:Request(); e:Flush()
Check(m.frame.height < WINDOW, "less content did not make the panel shorter")
m.config.statistics = true; m.job:Request(); e:Flush()
Check(G.small >= 10 and G.body >= 10 and G.title >= 10 and G.chip >= 18, "a font below 10 or a chip below 18")
-- Every control edge on the grid: the left inset, the column split, the right
-- inset. The pills keep their own widths; the slider spans the content.
local LEFT, RIGHT = { [0] = true, [G.half + G.gap] = true }, { [G.half] = true, [G.width] = true }
local function Shown(region)
    while region and region ~= m.frame do
        if not region.shown then return false end
        region = region.parent
    end
    return region == m.frame
end
for _, control in ipairs(Panel.controls) do
    if control.kind ~= "pill" and Shown(control) then
        local left, right = Edges(control, true)
        Check(LEFT[left - G.inset] and RIGHT[right - G.inset],
            ("%s sits off the grid: %s to %s"):format(tostring(control.label.text), left, right))
    end
end
local left, right = Edges(Panel.slider, true)
Check(left == G.inset and right == G.inset + G.width, "the slider does not span the content")
Check(select(2, Edges(mine, true)) == G.inset + G.width, "My score is off the right inset")
local class = Chip("needsMyClass").label
Check(class.wrap == false and class.points.LEFT and class.points.RIGHT and Chip("needsMyClass").tipTitle == class.text,
    "a long class name does not end in an ellipsis with the whole name in the tooltip")
-- Tooltips open beside the panel, level with the hovered control, in the
-- tooltip's own scale.
m.frame.scale, GameTooltip.scale = 1.5, .75
for _, control in ipairs({ Panel.slider, mine, Chip("hasTank"), Panel.chips[8], resetFilters }) do
    control.scripts.OnEnter(control)
    local point = GameTooltip.point
    Check(GameTooltip.anchor == "ANCHOR_NONE" and point[1] == "TOPLEFT" and point[2] == m.frame and point[3] == "TOPRIGHT"
        and point[4] == G.outer and math.abs(point[5] - Edges(control) * 2) < 1e-9, "a tooltip opens over the panel")
end
m.frame.scale = nil

-- Reset of the statistics asks with the Suite's question data (S.Confirm takes
-- a table); only the answer resets, and only the scope that was shown.
local resets = {}
P.GroupFinderStatistics.Reset = function(scope) resets[#resets + 1] = scope end
Click(m.reset)
Check(type(asked) == "table" and type(asked.text) == "string" and #resets == 0, "statistics Reset asks without question data")
asked.callback()
Check(#resets == 1 and resets[1] == m.config.scope, "the confirmed statistics Reset did not reset the shown scope")

-- Real panel, opt-in independently of the aggregate counter. Recycled
-- listings may not retain the old party's application stripe.
do
    local kept, opened, counters = {}, nil, {}
    NS.CharacterData = function(k)
        if k == "applications" then return counters end
        assert(k == "applicationHistory")
        return kept
    end
    S.ToolListWindow = { Open = function(_, spec) opened = spec end, Refresh = function() end,
        Close = function() opened = nil end }
    time = function() return 1700000000 end
    date = os.date
    C_LFGList.GetActivityInfoTable = function() return { isMythicPlusActivity = true, fullName = "Test" } end
    listings[1].info = Guard({ partyGUID = "party-test", activityIDs = { 7 }, numMembers = 3 })
    local countMembers = C_LFGList.GetSearchResultMemberCounts
    C_LFGList.GetSearchResultMemberCounts = function() error("history alone read group composition") end
    m.config.history, m.config.statistics, m.config.filters, m.config.listingMarks = true, false, false, false
    m:Refresh()
    e:Emit(m, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    e:Flush()
    Check(m.history.shown and not one.history.shown, "history enabled without a previous sign-up")
    e:Emit(m, "LFG_LIST_APPLICATION_STATUS_UPDATED", 1, "applied", "none")
    e:Flush()
    Check(one.history.shown and kept.head == 1, "previous group marked after the sign-up")
    Click(m.history)
    Check(opened and #opened.rows() == 1, "panel opens the character's history")
    listings[1].info = Guard({ partyGUID = "another-party", activityIDs = { 7 } })
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
    e:Flush()
    Check(not one.history.shown, "result ID reuse cannot mark a different party")
    local now, status, pending = 60, "none"
    GetTime = function() return now end
    local at, callback, starts = nil, nil, 0
    function m.context:After(delay, fn)
        assert(not callback or callback == fn, "competing rejection deadlines")
        at, callback, starts = now + delay, fn, starts + 1
    end
    function m.context:Cancel(fn)
        assert(fn == callback, "wrong rejection timer cancelled")
        at, callback = nil, nil
    end
    local function Advance(seconds)
        now = now + seconds
        if at and at <= now then
            local fire = callback
            at, callback = nil, nil
            fire(m)
            e:Flush()
        end
    end
    do
        local savedInfo = listings[1].info
        m.config.listingAge = true
        listings[1].info = Guard({ partyGUID = "age-test", age = 179, isDelisted = false })
        e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
        m:Refresh(); e:Flush()
        Check(one.age and one.age.shown and one.age.text == "2m" and at == now + 1,
            "visible listing does not share the next minute deadline")
        local beforeReads = reads
        Advance(1)
        Check(one.age.text == "3m" and beforeReads == reads, "age repaint re-read listing data")
        listings[1].info = Guard({ partyGUID = "age-test", age = secret, isDelisted = false })
        e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1); e:Flush()
        Check(not one.age.shown and not at, "unreadable age kept the last timer or label")
        listings[1].info, m.config.listingAge = savedInfo, false
        e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
        m:Refresh(); e:Flush()
        now, starts = 60, 0
    end
    local validations = 0
    C_LFGList.GetApplicationInfo = function(id)
        if id == 1 then validations = validations + 1 end
        return id, status, pending
    end
    local function Application(outcome, guid)
        listings[1].info = Guard({ partyGUID = guid, activityIDs = { 7 }, isDelisted = false })
        e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
        e:Emit(m, "LFG_LIST_APPLICATION_STATUS_UPDATED", 1, "applied", "none")
        status, rows[1].isApplication = outcome, true
        e:Emit(m, "LFG_LIST_APPLICATION_STATUS_UPDATED", 1, outcome, "applied")
        e:Flush()
    end
    m.config.statistics = true
    Application("declined_full", "party-test")
    Check(counters.expired == 1 and not counters.declined, "a full group counted as a manual rejection")
    m.config.statistics = false
    Check(kept[kept.head].outcome == "full" and opened.rows()[1].label:find("Group full", 1, true),
        "a full group was recorded as a rejection")
    for _, outcome in ipairs({ "declined_delisted", "timedout", "failed", "cancelled" }) do
        Application(outcome, "party-test")
        Check(not one.shown, "a finished application was covered as a rejection: " .. outcome)
    end
    Application("declined", "party-test")
    Check(at == 960 and starts == 1, "an active red stripe needs one expiry, other outcomes need none")
    Check(one.shown and one.history.shown and one.history.width == 5 and not one.cover,
        "a manual decline on Blizzard's application row needs a separate mark even in history-only mode")
    m.config.filters, m.config.battleRes, m.config.bloodlust, m.config.needsRole = true, false, false, false
    m:Refresh(); e:Flush()
    local previousFilter, previousSearch = saved, refreshed
    Click(Panel.declined)
    Check(m.config.hideDeclined and one.cover.shown and one.cover.mouse and Panel.count.text == "3 of 4 groups match",
        "the optional filter should cover a declined row without click-through and exclude it from the count")
    Check(saved == previousFilter and refreshed == previousSearch, "changing a local decline filter wrote or searched Blizzard's filters")
    validations = 0
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2)
    e:Flush()
    Check(validations == 1, "the count repeated the visible rejection check during the same repaint")
    local rejected = listings[1].info
    listings[1].info, status = Guard({ partyGUID = "new-party", isDelisted = false }), "none"
    hooks.LFGListSearchEntry_Update(rows[1])
    Check(not one.shown, "a recycled result ID covered a different party before the search result event")
    listings[1].info, status = rejected, "declined"
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
    e:Flush()
    Check(one.shown and one.cover.shown, "the actual rejected group lost its cover")
    Click(one.cover)
    Check(not one.cover.shown and one.history.shown and m.config.hideDeclined, "revealing one group should leave the filter on")
    rows[1].resultID, rows[2].resultID = 2, 1
    rows[1].isApplication, rows[2].isApplication = false, true
    hooks.LFGListSearchEntry_Update(rows[1]); hooks.LFGListSearchEntry_Update(rows[2]); e:Flush()
    Check(two.history.shown and two.history.width == 5 and not (two.cover and two.cover.shown),
        "a revealed rejection was covered again after scrolling")
    Click(Panel.declined); Click(Panel.declined)
    Check(two.cover.shown and starts == 1, "toggling the filter should hide the group again without restarting the timer")
    rows[1].resultID, rows[2].resultID = 1, 2
    rows[1].isApplication, rows[2].isApplication = true, false
    panel.shown = false; panel.scripts.OnHide(panel)
    Check(not at and not callback, "the hidden panel kept a rejection timer")
    panel.shown = true; panel.scripts.OnShow(panel); e:Flush()
    Check(at == 960 and starts == 2, "reopening the panel did not restore the original expiration time")
    Advance(15)
    listings[2].info = Guard({ partyGUID = "party-test", isDelisted = false })
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2)
    Application("declined", "second-group")
    Check(one.cover.shown and two.cover.shown and Panel.count.text == "2 of 4 groups match" and at == 960,
        "reusing result ID 1 for another application lost the first group's rejection")
    Advance(886)
    Check(one.cover.shown and not two.cover.shown and Panel.count.text == "3 of 4 groups match" and at == 975,
        "the first deadline did not repaint a static list and schedule the next visible rejection")
    pending = "applied"
    hooks.LFGListSearchEntry_Update(rows[1])
    Check(not one.shown, "a pending reapplication was covered")
    validations = 0
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2)
    e:Flush()
    Check(validations == 1 and not one.shown, "repaint must reuse the pending application check only for its own count")
    pending, status = nil, secret
    hooks.LFGListSearchEntry_Update(rows[1])
    Check(not one.shown, "a protected application was covered")
    status, rows[1].isApplication = "none", false
    listings[2].info = Guard({ partyGUID = "second-group", isDelisted = false })
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 2)
    listings[1].info = Guard({ partyGUID = "third-group", isDelisted = false })
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1); e:Flush()
    Check(two.cover.shown and not one.cover.shown, "the filter must follow the group rather than its result ID")
    Advance(15)
    Check(not two.cover.shown and two.history.width == 3 and not at and not Panel.count.shown,
        "a rejection, match count or timer outlived the last deadline")
    Click(resetFilters)
    Check(m.config.hideDeclined == false, "reset did not clear the local rejection filter")
    local head = kept.head
    m.config.history, m.config.hideDeclined = false, true
    m:Refresh(); e:Flush()
    Application("declined", "private-group")
    Check(one.shown and one.cover.shown and kept.head == head,
        "the filter must work without enabling saved history or recording an application")
    Click(one.cover); Click(Panel.declined)
    Check(Panel.declined.shown and not at, "the only active filter cannot be switched back on or left a timer")
    Click(Panel.declined)
    Check(one.shown and one.cover.shown and at, "a filter-only session forgot the rejection after reactivation")
    listings[1].info = Guard({ partyGUID = "private-group", isDelisted = true })
    e:Emit(m, "LFG_LIST_SEARCH_RESULT_UPDATED", 1); e:Flush()
    Check(not one.shown and not at, "the removed listing stayed covered or left a timer")
    Application("declined", secret)
    Check(not one.shown, "a missing public party GUID fell back to the result ID")
    local stats = P.GroupFinderStatistics
    for i = 1, 129 do
        listings[1].info = Guard({ partyGUID = "cap-" .. i, activityIDs = { 7 }, isDelisted = false })
        stats.Changed(1, "applied", "none", m.config)
        stats.Changed(1, "declined", "applied", m.config)
    end
    Check(not stats.Declined("cap-1", now) and stats.Declined("cap-2", now) and stats.Declined("cap-129", now),
        "rejections should keep the last 128 parties independently of recycled result IDs")
    stats.ClearDeclines()
    m.config.hideDeclined, rows[1].isApplication = false, false
    C_LFGList.GetSearchResultMemberCounts = countMembers
    m.config.history, m.config.statistics, m.config.filters, m.config.listingMarks = false, true, true, true
    m:Refresh()
    e:Flush()
    Check(not m.history.shown and not opened, "disabling history releases its view")
end

-- A picked dungeon outside the season list (an earlier season, an import, the
-- menu in Options) limits the search too, so it has a lit chip that drops it.
do
    local function Lit()
        local ids = {}
        for i = 1, Panel.dungeons do
            local chip = Panel.chips[i]
            if chip.shown and chip.selected then ids[#ids + 1] = chip.id end
        end
        return table.concat(ids, ",")
    end
    local function Sent() return table.concat(saved.activities, ",") end
    local lists = 0
    C_LFGList.GetAvailableActivityGroups = function() lists = lists + 1; return { 7 } end
    C_LFGList.GetActivityGroupInfo = function(id) if id ~= 999 then return "Dungeon " .. id end end
    panel.scripts.OnHide(panel); panel.shown = false
    m.config.activities = "245,999"
    hooks.LFGListSearchPanel_SetCategory(panel, 2); hooks.LFGListSearchPanel_DoSearch(panel)
    panel.shown = true; panel.scripts.OnShow(panel); e:Flush()
    Check(Sent() == "245,999" and Lit() == Sent(), "a pick from an earlier season limits the search unseen")
    Check(Panel.chips[2].label.text == "Dungeon 245" and Panel.chips[3].label.text == "#999", "an old pick is not named")
    local tall = m.frame.height
    Searches(Panel.chips[2], true, "dropping an old pick does not search")
    Check(Sent() == "999" and Lit() == "999" and m.frame.height == tall, "a dropped pick stays or moves the layout")
    lists = 0; S.Set("groupFinderTools", "activities", "7"); e:Flush()
    Check(Lit() == "7" and lists == 0, "a pick with a chip read the dungeon list again")
    S.Set("groupFinderTools", "activities", "7,300"); e:Flush()
    Check(Lit() == "7,300" and Panel.chips[2].label.text == "Dungeon 300", "a dungeon picked in Options has no chip")
    for i = 1, 2 do Searches(Panel.chips[i], true, "a dungeon chip does not search") end
    Check(Sent() == "" and Lit() == "", "no dungeon is lit, yet the search is limited")
end

-- Closing stops everything; disabling clears the marks.
panel.shown = false; panel.scripts.OnHide(panel)
Check(not m.context.events.LFG_LIST_SEARCH_RESULTS_RECEIVED and not m.context.events.GROUP_ROSTER_UPDATE, "closed: no events")
reads = 0; hooks.LFGListSearchEntry_Update(rows[1]); hooks.LFGListSearchPanel_SetCategory(panel)
Check(reads == 0, "closed: hooks return at once")
m.active = false; m:Disable()
Check(not two.shown, "disable hides the marks")
print(("group finder panel: %d checks passed"):format(checks))
