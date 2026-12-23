local root = assert(arg[1])
local originalLoad, P = loadfile
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    return function(addon, ns)
        if path:find("/Menu/Bridge.lua", 1, true) then P = ns end
        return chunk(addon, ns)
    end
end
assert(originalLoad(root .. "/tools/tests/suite_cooldown_manager_options_contract.lua"))()
loadfile = originalLoad

-- Use the real host scheduler and the Suite fixture's measurable section bodies.
local locked, now = false, 0
GetTime = function() return now end
local M = { Widgets = { _Shared = {} }, Theme = {}, cache = {}, IsConfigCombatLocked = function() return locked end }
local host = os.getenv("MSUF_SUITE_TEST_HOST") or root .. "/../MidnightSimpleUnitFrames-8.0"
local ns = { MSUF2 = M, Require = function() end, ExportPublic = function() end }
assert(loadfile(host .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))("MSUF", ns)
assert(loadfile(host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Widgets_PageBuilder.lua"))("MSUF", ns)
local fixtureBuilder = P.W.PageBuilder
P.W.EnsureSectionContent = M.Widgets.EnsureSectionContent
P.W.PageBuilder = function(ctx)
    local b = fixtureBuilder(ctx)
    b.LazyCollapsibleSection = M.Widgets.PageBuilder(ctx).LazyCollapsibleSection
    local shell = b.CollapsibleSection
    function b:CollapsibleSection(id, ...)
        local body = shell(self, id, ...)
        body._msuf2CollapsibleEntry.open = true -- restore a layout with all sections open
        return body
    end
    return b
end
local key = "suite_cooldownManager"
local function Build(hidden)
    local ctx = { key = key, wrapper = CreateFrame("Frame"), width = 720, refreshers = {}, widgets = {},
        sections = {}, pageItems = {}, entry = {}, hiddenBuild = hidden }
    M.cache[key] = ctx.entry
    ctx.entry.context, ctx.entry.wrapper = ctx, ctx.wrapper
    P.M.pages[key].build(ctx)
    return ctx
end
local function Count(ctx)
    local total = 0
    for _, body in ipairs(ctx.sections) do
        if body.finished then total = total + 1 end
    end
    return total
end
local function Tick(ctx)
    now = now + 0.016
    for _, frame in ipairs(ctx.wrapper.children or {}) do
        local update = frame:GetScript("OnUpdate")
        if update and frame:IsVisible() then update(frame, 0.016) end
    end
end
local ctx = Build()
local card, basics = ctx.sections[1], ctx.sections[2]
assert(not card.finished and not basics.finished and Count(ctx) == 1, "navigation built settings bodies inline")
assert(card.headerSwitch and basics.headerSwitch and card._msufSuiteSectionReset, "header actions must be ready on navigation")
ctx.wrapper:Hide()
Tick(ctx)
assert(Count(ctx) == 1, "hidden page built a body")
ctx.wrapper:Show()
locked = true
Tick(ctx)
assert(Count(ctx) == 1 and not P.W.EnsureSectionContent(card), "combat built a body")
locked = false
for _, body in ipairs(ctx.sections) do
    local refresh = body._msuf2CollapsibleEntry._msuf2RefreshState
    if refresh then refresh() end
end
local last = ctx.sections[#ctx.sections]
last._msuf2CollapsibleEntry.open = false
-- Ordinary navigation spreads the open bodies over separate frames.
-- An exact search is synchronous and is exercised on its own page below.
for i = 2, #ctx.sections - 1 do
    local before = Count(ctx)
    Tick(ctx)
    assert(Count(ctx) == before + 1, "expected exactly one open settings body on frame " .. i)
end
Tick(ctx)
assert(card.finished == 1 and basics.finished == 1 and not last.finished, "body built twice or after closing")
last._msuf2CollapsibleEntry.open = true
last._msuf2CollapsibleEntry._msuf2RefreshState()
Tick(ctx)
assert(last.finished == 1, "reopened section was stranded")
local stale = Build()
local hidden = Build(true)
Tick(stale)
assert(Count(stale) == 1, "replaced layout built a body")
assert(Count(hidden) == #hidden.sections, "hidden index build omitted controls")

-- Lower exact hits move as sections above them acquire their full height.
local search = Build()
local body = search.sections[#search.sections]
body.parent = search.wrapper
search.entry.sections = { [body.sectionId] = body }
local target = CreateFrame("Frame", nil, body)
search.wrapper.top = 2000
target.GetTop = function() return 1700 - Count(search) * 100 end
M.RuntimeControlCatalog = { ResolveExactTarget = function() return {}, target end }
M.MenuTimer = { After = function(_, callback) callback() end }
M.frame, M.scrollFrame, M.scrollChild = search.wrapper, CreateFrame("Frame"), CreateFrame("Frame")
M.scrollChild:SetHeight(5000)
search.wrapper._msuf2SearchHighlight = CreateFrame("Frame", nil, body)
M.activeKey = key
M.Lines = function(value) return value:gmatch("[^\r\n]+") end
M.KeySetFromWords = function() return {} end
M.Search = { _RoutingContext = { NormalizeSearchText = tostring, SearchCombatLocked = M.IsConfigCombatLocked,
    ContentWidth = function() return 720 end, ContentHeight = function() return 600 end } }
assert(loadfile(host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_Routing.lua"))("MSUF", { MSUF2 = M, History = {}, Require = function() end })
assert(M.Search._RoutingAPI.ScrollToSearchAnchor(key, nil, nil, nil, { sectionId = body.sectionId, controlId = "target" }))
assert(body.finished == 1 and Count(search) == #search.sections,
    "exact search must settle open bodies before scrolling to its target")
for i = 1, #search.sections do Tick(search) end
assert(M.scrollFrame.scroll == search.wrapper.top - target:GetTop() - 44, "search stopped at the placeholder position")
print("CDM page build budget: navigation, individual visible frames, close, combat, exact search and hidden index passed")
