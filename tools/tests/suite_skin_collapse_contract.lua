-- Real providers, native layout callbacks and immediately recycled rows.
local root = assert(arg[1])
local mode = arg[3]
arg[3] = "coverage"
local H = assert(loadfile(root .. "/tools/tests/suite_skin_menu_transitions_contract.lua"))()
arg[3] = mode
local NS, Frame = H.NS, H.Frame
local checks = 0
local function Check(value, message) checks = checks + 1; assert(value, message) end
local function Node(data, parent, size)
    local node = { data = data, parent = parent, size = size or 0 }
    function node:GetData() return self.data end
    function node:GetParent() return self.parent end
    function node:GetSize() return self.size end
    function node:IsCollapsed() return self.collapsed end
    return node
end
local function List(parent, tree)
    local box = Frame(parent, true)
    box.provider, box.offset, box.rows = {}, 0, {}
    if tree then function box.provider:GetRootNode() return self end end
    function box:GetDataProvider() return self.provider end
    function box:GetDerivedScrollOffset() return self.offset end
    function box:ForEachFrame(callback) for _, row in ipairs(self.rows) do callback(row) end end
    return box
end
local function Row(box, node, top, label)
    local row = Frame(box, true)
    row.node, row.top, row.height = node, top, 20
    function row:GetElementData() return self.node end
    row.label = row:CreateFontString()
    row.label.kind, row.label.text = "FontString", label or "Native label"
    function row:GetRegions() return self.label end
    return row
end
local box = List(UIParent, true)
local a, b = Node({ isCategory = true }, nil, 2), Node({ isParent = true }, nil, 1)
local child, tail = Node({ entryID = 1 }, a), Node({ entryID = 2 }, b)
local header, entry, second, last = Row(box, a, 400), Row(box, child, 380), Row(box, b, 360), Row(box, tail, 340)
header.StateIcon, second.CollapseIcon = Frame(header), Frame(second)
box.rows = { header, entry, second, last }
NS.GenericWindows.trackContent(box, "generic-tree")
a.collapsed, b.collapsed = true, true
entry:Hide(); entry.top, entry.node = nil, nil
last:Hide(); last.top, last.node = nil, nil
box:TriggerEvent("released", entry, child)
box:TriggerEvent("released", last, tail)
second.top, box.rows = 380, { header, second }
box:TriggerEvent("layout")
local state = NS.AddonListMotion.scrollStates[box]
Check(state and state.records[second].group and state.records[second].group:IsPlaying(),
    "generic native tree categories did not collapse like AddOns")
Check(state.records[header].arrowGroup:IsPlaying(), "generic header glyph did not animate")
local firstGhost, lastGhost = state.records[entry].ghost, state.records[last].ghost
Check(firstGhost.group:IsPlaying() and lastGhost.group:IsPlaying(), "CollapseAll lost a closing branch")
Check(firstGhost.clip ~= lastGhost.clip, "different branches share a destructive clip")
Check(firstGhost.fonts[1].text == "Native label", "native recycled row lost its cached appearance")
Check(not NS.ContentMotion.records[box], "tree toggle also started a result fade")
-- Recycling, scrolling, filtering and geometry changes are not disclosures.
firstGhost.group:Finish(); lastGhost.group:Finish()
local plays = state.records[second].group.plays
box.offset = 20
second.top = 400
box:TriggerEvent("layout")
Check(state.records[second].group.plays == plays, "ordinary scrolling started collapse motion")
box.provider = { GetRootNode = function(self) return self end }
box:TriggerEvent("layout")
Check(state.records[second].group.plays == plays, "provider replacement invented a tree toggle")
NS.GenericWindows.releaseContent("generic-tree")
Check(not state.active and not state.registered, "generic owner release retained observers")

-- Blizzard's AddOns tree never removes root entries when a category closes.
-- Only the nested rows need an owned copy to finish the exit animation.
local nativeRoot = Frame(UIParent, true)
local nativeBox = List(nativeRoot, true)
nativeRoot.ScrollBox = nativeBox
local treeRoot = Node({})
local categoryNode = Node({ category = "Group" }, treeRoot, 1)
local childNode = Node({ addonIndex = 1 }, categoryNode)
local looseNode = Node({ addonIndex = 2 }, treeRoot)
local function NativeDepth(node) return node.parent and node.parent:GetDepth() + 1 or 0 end
treeRoot.GetDepth, categoryNode.GetDepth, childNode.GetDepth, looseNode.GetDepth = NativeDepth, NativeDepth, NativeDepth, NativeDepth
local categoryRow, childRow = Row(nativeBox, categoryNode, 400), Row(nativeBox, childNode, 380)
local looseRow = Row(nativeBox, looseNode, 360)
childRow.Title = childRow.label
nativeBox.rows = { categoryRow, childRow, looseRow }
Check(NS.AddonListMotion.Attach(nativeRoot, "native-addon-list"), "native AddOns list could not attach")
local nativeState = NS.AddonListMotion.states[nativeRoot]
Check(not nativeState.records[categoryRow].ghost and not nativeState.records[looseRow].ghost,
    "root AddOns rows captured unused collapse artwork")
local childGhost = nativeState.records[childRow].ghost
Check(childGhost and childGhost.fonts[1].text == "Native label", "nested AddOns row lost its artwork copy")
do
    local walks, visit = 0, nativeBox.ForEachFrame
    function nativeBox:ForEachFrame(callback)
        walks = walks + 1
        visit(self, callback)
    end
    nativeRoot:Hide()
    nativeRoot:Show()
    nativeBox:TriggerEvent("layout")
    nativeRoot:Fire("OnShow")
    Check(walks == 1, "AddOns repeated the native opening layout")
    nativeRoot:Hide()
    nativeRoot:Show()
    nativeRoot:Fire("OnShow")
    Check(walks == 2 and nativeState.hadSnapshot, "AddOns lost its fallback after a hide")
end
categoryNode.collapsed = true
nativeBox:TriggerEvent("released", childRow, childNode)
Check(childGhost.group:IsPlaying(), "native AddOns category lost its exit animation")
NS.AddonListMotion.DisableOwner("native-addon-list")

-- A visible AddOns list can already have generic copies when its adapter attaches.
local function CheckAddonListHandoff()
    local root = Frame(UIParent, true)
    local box = List(root, true)
    root.ScrollBox = box
    local tree = Node({})
    local branch = Node({ category = "Group" }, tree, 1)
    local child = Node({ addonIndex = 1 }, branch)
    local replacement = Node({ addonIndex = 2 }, branch)
    local leaving = Node({ addonIndex = 3 }, branch)
    tree.GetDepth, branch.GetDepth = NativeDepth, NativeDepth
    child.GetDepth, replacement.GetDepth, leaving.GetDepth = NativeDepth, NativeDepth, NativeDepth
    local row = Row(box, child, 380, "Original title")
    row.Title = row.label
    local header, leavingRow = Row(box, branch, 400), Row(box, leaving, 360)
    box.rows = { header, row, leavingRow }
    NS.GenericWindows.trackContent(box, "addon-handoff-generic")
    local state = NS.AddonListMotion.scrollStates[box]
    local oldCopy = state.records[row].ghost
    Check(oldCopy and #oldCopy.fonts == 1 and oldCopy.clip ~= state.ghostClip,
        "generic AddOns discovery must capture only the visible row art")
    local closingCopy = state.records[leavingRow].ghost
    branch.collapsed = true
    box:TriggerEvent("released", leavingRow, leaving)
    Check(closingCopy.group:IsPlaying(), "generic discovery did not start the pending exit animation")
    branch.collapsed, box.rows = false, { header, row }
    row.node, row.label.text = replacement, "Loaded addon"
    box:TriggerEvent("initialized", row, replacement)
    Check(NS.AddonListMotion.Attach(root, "addon-handoff-native"), "AddOns adapter failed to adopt the tracked list")
    local copy = state.records[row].ghost
    Check(copy ~= oldCopy and copy.clip == state.ghostClip and not state.ghostRows[oldCopy],
        "dedicated AddOns adapter retained the generic closing copy")
    Check(not closingCopy.group:IsPlaying() and not closingCopy.frame:IsShown() and state.ghostActive == 0,
        "AddOns handoff left a generic exit animation active")
    Check(copy.fonts[1].text == "Loaded addon" and #copy.fonts == 4 and #copy.textures == 3,
        "dedicated AddOns adapter did not capture the recycled row and allocate all native regions")
    Check(NS.AddonListMotion.Attach(root, "addon-handoff-native") and state.records[row].ghost == copy,
        "reapplying the AddOns adapter discarded a dedicated copy")
    branch.collapsed = true
    box:TriggerEvent("released", row, replacement)
    Check(copy.group:IsPlaying(), "adopted AddOns row lost its exit animation")
    NS.AddonListMotion.DisableOwner("addon-handoff-native")
    NS.GenericWindows.releaseContent("addon-handoff-generic")
    Check(not state.active and not copy.group:IsPlaying(), "released AddOns owners retained the closing animation")
end
CheckAddonListHandoff()

-- Settings replaces initializer tables and its provider on every disclosure.
local settings = Frame(UIParent, true)
function settings:CreateCategories() end
function settings:GetCategorySet() return 1 end
local flat = List(settings)
local category = { expanded = true }
function category:IsExpanded() return self.expanded end
function category:GetSubcategories() return { 1 } end
function category:GetParentCategory() end
local sibling = { expanded = true, IsExpanded = category.IsExpanded, GetSubcategories = category.GetSubcategories,
    GetParentCategory = category.GetParentCategory }
local parentRow = Row(flat, { data = { category = category } }, 400)
local childCategory = { IsExpanded = category.IsExpanded, expanded = true, GetSubcategories = function() return {} end,
    GetParentCategory = function() return category end }
local childRow = Row(flat, { data = { category = childCategory } }, 380)
local tailRow = Row(flat, { data = { category = sibling } }, 360)
parentRow.Toggle = Frame(parentRow)
flat.rows = { parentRow, childRow, tailRow }
NS.GenericWindows.trackContent(flat, "settings-collapse")
category.expanded = false
flat:TriggerEvent("released", childRow, childRow.node)
flat.provider = {}
parentRow.node, tailRow.node = { data = { category = category } }, { data = { category = sibling } }
tailRow.top, flat.rows = 380, { parentRow, tailRow }
flat:TriggerEvent("layout")
local linear = NS.AddonListMotion.scrollStates[flat]
Check(linear and linear.records[tailRow].group and linear.records[tailRow].group:IsPlaying(),
    "Settings provider rebuild lost its accordion transition")
Check(linear.records[childRow].ghost.group:IsPlaying(), "Settings closed children disappeared without a transition")
Check(not NS.ContentMotion.records[flat], "Settings disclosure received a second full-list fade")
-- One native observer group survives independent adopters until the last lease.
NS.GenericWindows.trackContent(flat, "second-settings-owner")
NS.GenericWindows.releaseContent("settings-collapse")
Check(linear.active, "one owner disabled another owner's collapse animation")
NS.GenericWindows.releaseContent("second-settings-owner")
Check(not linear.active and not linear.registered, "last owner retained collapse callbacks")
Check(H.ForeignWrites() == 0, "collapse motion changed native alpha, anchors or ownership")
-- Each verified linear schema runs through the real result dispatcher.
for _, kind in ipairs({ "reputation", "skills", "currency", "achievement", "dungeon" }) do
    local panel = Frame(UIParent, true)
    local names = { reputation = "ReputationFrame", skills = "SkillsFrame", currency = "TokenFrame",
        achievement = "AchievementFrameCategories", dungeon = "LFDQueueFrame" }
    function panel:GetName() return names[kind] end
    local list = List(panel)
    local function Data(id, header, collapsed)
        if kind == "achievement" then return { id = id, parent = header and true or 100, collapsed = collapsed } end
        if kind == "dungeon" then return { dungeonID = id } end
        local data = { isHeader = header, name = "Entry" .. id, isCollapsed = collapsed, isHeaderExpanded = not collapsed,
            currencyListDepth = header and 0 or 1 }
        data[({ reputation = "factionID", skills = "skillID", currency = "currencyID" })[kind]] = id
        return data
    end
    local first, child, following = Row(list, Data(100, true, false), 400), Row(list, Data(101, false), 380),
        Row(list, Data(200, true, false), 360)
    first.ToggleCollapseButton = Frame(first)
    if kind == "dungeon" then
        first.expandOrCollapseButton, following.expandOrCollapseButton = Frame(first), Frame(following)
        child.expandOrCollapseButton = Frame(child); child.expandOrCollapseButton:Hide()
        first.isCollapsed, following.isCollapsed = false, false
    end
    list.rows = { first, child, following }
    NS.GenericWindows.trackContent(list, kind)
    list:TriggerEvent("released", child, child.node)
    first.node, first.isCollapsed = Data(100, true, true), true
    following.node, following.top, list.rows, list.provider = Data(200, true, false), 380, { first, following }, {}
    list:TriggerEvent("layout")
    local record = NS.AddonListMotion.scrollStates[list]
    Check(record and record.records[following].group and record.records[following].group:IsPlaying(), kind .. " list did not collapse")
    Check(record.records[child].ghost.group:IsPlaying(), kind .. " closing copy was lost")
    Check(not NS.ContentMotion.records[list], kind .. " collapse multiplied the full result fade")
    NS.GenericWindows.releaseContent(kind)
end

-- Legacy ScrollFrames rebuild complete pools before their post-layout hook.
NS.GenericWindows.SetCollapseMotionProvider = function(track) NS.GenericWindows.trackCollapse = track end
NS.AdapterKit = { Path = function(object, ...)
    for index = 1, select("#", ...) do object = NS.Safety.Field(object, select(index, ...)) end
    return object
end }
hooksecurefunc = function(target, key, callback)
    if type(target) == "string" then callback, key, target = key, target, _G end
    local native = assert(target[key])
    target[key] = function(...) native(...); callback(...) end
end
H.Load("Rendering/CollapseCollectionRows.lua")
H.Load("Rendering/CollapseCollections.lua")
local quest = Frame(UIParent, true)
quest.kind = "ScrollFrame"
local h = Frame(quest, true)
h.sortKey, h.isCollapsed, h.top = "zone-a", false, 400
local title = Row(quest, {}, 380)
title.info = { questID = 21, header = { headerSortKey = "zone-a" } }
local following = Frame(quest, true)
following.sortKey, following.isCollapsed, following.top = "zone-b", false, 360
local function NativePool(rows)
    local pool = { rows = rows }
    function pool:EnumerateActive()
        local index = 0
        return function() index = index + 1; return self.rows[index] end
    end
    return pool
end
quest.headerFramePool, quest.titleFramePool = NativePool({ h, following }), NativePool({ title })
QuestLogQuests_Update = function()
    title:Hide(); title.top, title.info = nil, nil
    quest.titleFramePool.rows = {}
    h.isCollapsed, following.top = true, 380
end
NS.CollapseCollections.Track(quest, "quest-pool")
QuestLogQuests_Update()
local questState = NS.AddonListMotion.scrollStates[quest]
Check(questState and questState.records[following].group:IsPlaying(), "Quest pool completion did not animate")
Check(questState.records[title].ghost.group:IsPlaying(), "Quest pool reset erased its closing copy")
quest:Fire("OnVerticalScroll", 20)
Check(not questState.records[title].ghost.group:IsPlaying() and not questState.records[following].group:IsPlaying(),
    "legacy scrolling retained closing copies or row travel")
NS.AddonListMotion.DisableOwner("quest-pool")

local function CheckQuestCaptureBudget()
    local box = Frame(UIParent, true)
    box.kind, box.top, box.height = "ScrollFrame", 400, 120
    function box:GetEffectiveAlpha() return 1 end
    local header = Frame(box, true)
    header.sortKey, header.isCollapsed, header.top = "visible", false, 400
    local visible, partial, offscreen = Row(box, {}, 380), Row(box, {}, 285), Row(box, {}, 460)
    local regionReads, safetyChecks, writes = 0, 0, 0
    local titles = { visible, partial, offscreen }
    for index, row in ipairs(titles) do
        row.info = { questID = index, header = { headerSortKey = "visible" } }
        row.GetRegions = function(self) regionReads = regionReads + 1 return self.label end
        row.label.IsForbidden = function() safetyChecks = safetyChecks + 1 return false end
        function row.label:GetEffectiveAlpha() return 1 end
        row.label.top = row.top
    end
    box.headerFramePool, box.titleFramePool = NativePool({ header }), NativePool(titles)
    NS.CollapseCollections.Track(box, "quest-budget")
    local engine = NS.AddonListMotion
    local state = engine.scrollStates[box]
    local visibleCopy = state.records[visible].ghost
    local function CountWrites(region, name)
        local native = region[name]
        region[name] = function(self, ...) writes = writes + 1 return native(self, ...) end
    end
    for _, name in ipairs({ "SetText", "SetFont", "SetTextColor", "SetPoint", "SetAlpha", "SetSize", "Show" }) do
        CountWrites(visibleCopy.fonts[1], name)
    end
    regionReads, safetyChecks, writes = 0, 0, 0
    for _ = 1, 12 do
        visible:Hide()
        visible.info = { questID = 1, header = { headerSortKey = "visible" } }
        visible:Show()
        engine.RebuildCollection(box)
    end
    print(("Quest warm repool (12 updates): %d region walks, %d forbidden checks, %d snapshot writes")
        :format(regionReads, safetyChecks, writes))
    Check(writes == 0, "unchanged quest repool rewrote the snapshot")
    Check(regionReads == 36 and safetyChecks <= 432, "quest refresh repeated a region walk or its read guards")
    Check(state.records[partial].ghost and state.records[offscreen].ghost,
        "quest capture dropped artwork that can move into the viewport")

    visible.info = { questID = 91, header = { headerSortKey = "visible" } }
    visible.label.text = "Recycled title"
    visible.label.color = { 0.8, 0.4, 0.2, 1 }
    engine.RebuildCollection(box)
    Check(visibleCopy.node == "quest:91" and visibleCopy.fonts[1].text == "Recycled title"
        and visibleCopy.fonts[1].color[2] == 0.4, "quest repool reused a stale quest or style snapshot")
    visible.label.color = { 0.3, 0.5, 0.7, 1 }
    engine.RebuildCollection(box)
    Check(visibleCopy.fonts[1].color[2] == 0.5, "same quest snapshot missed a visible recolor")

    regionReads, safetyChecks, writes = 0, 0, 0
    for offset = 1, 12 do
        box.scrollOffset = offset
        box:Fire("OnVerticalScroll", offset)
    end
    Check(regionReads == 0 and safetyChecks == 0 and writes == 0, "scrolling unchanged quest rows recaptured artwork")

    box.scrollOffset = 100
    offscreen.top, offscreen.label.top = 340, 340
    box:Fire("OnVerticalScroll", 100)
    Check(state.records[offscreen].ghost and state.records[offscreen].ghost.node == "quest:3",
        "scrolling into the viewport did not capture the quest")

    box.top = nil
    partial.top, partial.label.top = 110, 110
    engine.RebuildCollection(box)
    Check(state.records[partial].ghost.node == "quest:2", "unavailable viewport geometry discarded a snapshot")

    box:Hide()
    visible.label.text = "Reopened title"
    box:Show()
    box:Fire("OnShow")
    Check(visibleCopy.fonts[1].text == "Reopened title", "quest reopen reused old snapshot artwork")
    -- M/L show the scroll frame before Blizzard finishes rebuilding its pools.
    H.HoldJobs()
    regionReads = 0
    box:Hide()
    engine.RebuildCollection(box)
    box:Show()
    box:Fire("OnShow")
    engine.RebuildCollection(box)
    NS.CollapseCollections.Track(box, "quest-budget")
    box:Fire("OnVerticalScroll", 0)
    visible.label.text = "Final quest"
    engine.RebuildCollection(box)
    H.DrainJobs()
    print(("Quest reopen with two repools: %d region walks"):format(regionReads))
    Check(regionReads == 3 and visibleCopy.fonts[1].text == "Final quest",
        "quest reopen did not capture exactly one final set of rows")
    visible.label.text = "Later update"
    engine.RebuildCollection(box)
    Check(regionReads == 6 and visibleCopy.fonts[1].text == "Later update",
        "visible quest update was delayed after reopening")
    H.HoldJobs()
    box:Hide()
    box:Show()
    box:Fire("OnShow")
    box:Hide()
    Check(H.DrainJobs() == 0 and regionReads == 6, "hidden map kept its pending capture")
    NS.AddonListMotion.DisableOwner("quest-budget")
end
CheckQuestCaptureBudget()

local function CheckQuestExitEntersClip()
    local box = Frame(UIParent, true)
    box.kind, box.top, box.height = "ScrollFrame", 400, 120
    local header = Frame(box, true)
    header.sortKey, header.isCollapsed, header.top, header.height = "parent", false, 350, 20
    local child = Row(box, {}, 240)
    child.label.top = child.top
    child.info = { questID = 101, header = { headerSortKey = "parent" } }
    box.headerFramePool, box.titleFramePool = NativePool({ header }), NativePool({ child })
    NS.CollapseCollections.Track(box, "quest-clip")
    local record = NS.AddonListMotion.scrollStates[box].records[child]
    Check(record.ghost ~= nil, "below-viewport quest lost a copy that can enter the viewport")
    header.isCollapsed = true
    child:Hide()
    box.titleFramePool.rows = {}
    NS.AddonListMotion.RebuildCollection(box)
    Check(record.ghost.group:IsPlaying() and record.ghost.targetTop > 280,
        "collapse did not keep the closing artwork entering the visible clip")
    NS.AddonListMotion.DisableOwner("quest-clip")
end
CheckQuestExitEntersClip()

local nativeSection = Frame(UIParent, true)
nativeSection.myID, nativeSection.parentID, nativeSection.expanded = 27123, 1409, true
Check(NS.CollapseCollectionRows.Encounter({}, nativeSection) == "header:27123",
    "native journal myID section was not recognized")
local alphaList = List(UIParent, true)
function alphaList:GetEffectiveAlpha() return 1 end
local alphaHeader, alphaChild = Node({}, nil, 1), Node({})
alphaChild.parent = alphaHeader
local ah, ac = Row(alphaList, alphaHeader, 400), Row(alphaList, alphaChild, 380)
ac.alpha = 0.5
function ac.label:GetEffectiveAlpha() return 0.5 end
alphaList.rows = { ah, ac }
NS.GenericWindows.trackContent(alphaList, "alpha-collapse")
alphaHeader.collapsed = true
alphaList:TriggerEvent("released", ac, alphaChild)
alphaList.rows = { ah }
alphaList:TriggerEvent("layout")
local alphaCopy = NS.AddonListMotion.scrollStates[alphaList].records[ac].ghost
Check(math.abs(alphaCopy.fonts[1].alpha * alphaCopy.alpha.ToAlpha - 0.5) < 0.001,
    "closing copy compounded native row opacity")
NS.GenericWindows.releaseContent("alpha-collapse")

local function CheckCompositor()
    local probes = 0
    local proxy = Frame(UIParent, true)
    proxy.AttachTexture, proxy.AttachFontString, proxy.AttachFrame, proxy.AttachTemplate = function() end, function() end, function() end, function() end
    proxy.CreateAnimationGroup = nil
    setmetatable(proxy, { __index = function(_, key) if key == "CreateAnimationGroup" then probes = probes + 1 end end })
    local list = List(UIParent, true)
    list.rows = { proxy }
    NS.GenericWindows.trackContent(list, "compositor-collapse")
    list:TriggerEvent("layout")
    Check(probes == 0, "compositor row indexed a disallowed animation method")
    Check(NS.CollapseRows.Arrow({ StateIcon = proxy }) == nil and probes == 0,
        "compositor glyph indexed a disallowed animation method")
    NS.GenericWindows.releaseContent("compositor-collapse")
end
CheckCompositor()

local function CheckRetargetAndCache()
    local list = List(UIParent, true)
    local parent, child, following = Node({}, nil, 1), Node({}), Node({})
    child.parent = parent
    local h, c, tail = Row(list, parent, 400), Row(list, child, 380, "old label"), Row(list, following, 360)
    list.rows = { h, c, tail }
    NS.GenericWindows.trackContent(list, "result-collapse")
    c.label.text = "new provider label"
    list.provider = { GetRootNode = function(self) return self end }
    list:TriggerEvent("layout")
    local record = NS.AddonListMotion.scrollStates[list].records[c]
    Check(record.ghost.fonts[1].text == "new provider label", "provider replacement retained stale closing text")
    c.label.text = "updated native label"
    list:TriggerEvent("initialized", c)
    list:TriggerEvent("layout")
    Check(record.ghost.fonts[1].text == "updated native label", "native row initialization retained stale closing text")
    Check(NS.ContentMotion.records[list].group:IsPlaying(), "provider replacement fixture did not start its result fade")
    parent.collapsed = true
    c:Hide(); c.top, c.node = nil, nil
    list:TriggerEvent("released", c, child)
    tail.top, list.rows = 380, { h, tail }
    list:TriggerEvent("layout")
    Check(not NS.ContentMotion.records[list].group:IsPlaying(), "same-provider collapse retained a previous full-list fade")
    Check(record.ghost.fonts[1].text == "updated native label" and record.ghost.group:IsPlaying(),
        "collapse lost the refreshed native row snapshot")
    NS.GenericWindows.releaseContent("result-collapse")
end
CheckRetargetAndCache()

local function CheckJournal()
    local journal = Frame(UIParent, true)
    journal.encounterID = 91
    local scroll = Frame(journal, true)
    local encounter = { info = { detailsScroll = scroll }, usedHeaders = {} }
    journal.encounter = encounter
    local first, second = Frame(scroll, true), Frame(scroll, true)
    first.myID, first.parentID, first.expanded, first.top = 510, 0, true, 400
    second.myID, second.parentID, second.expanded, second.top = 520, 0, true, 340
    first.description, second.description = first:CreateFontString(), second:CreateFontString()
    first.description.kind, first.description.top, first.description.text = "FontString", 380, "first body"
    second.description.kind, second.description.top, second.description.text = "FontString", 320, "second body"
    function first:GetRegions() return self.description end
    function second:GetRegions() return self.description end
    encounter.usedHeaders = { first, second }
    EncounterJournal_ToggleHeaders = function(_, doNotShift)
        if doNotShift then first.expanded = false; first.description:Hide(); return end
        EncounterJournal_ToggleHeaders(first, true)
        second.top, second.description.top = 380, 360
    end
    EncounterJournal_DisplayEncounter = function() end
    NS.CollapseCollections.TrackRoot(journal, "native-journal")
    EncounterJournal_ToggleHeaders(first)
    local state = NS.AddonListMotion.scrollStates[scroll]
    Check(state.records[second].group and state.records[second].group:IsPlaying(),
        "recursive journal callback consumed collapse before final native layout")
    Check(not state.records[second.description].group or not state.records[second.description].group:IsPlaying(),
        "journal body inherited the header translation twice")
    Check(state.records[first.description].ghost.group:IsPlaying(), "journal closing body was not retained")
    local copy = state.records[second].ghost
    Check(not copy or copy.fontCount == 0, "journal header duplicated its separately tracked description")
    state.records[second].group.progress = 0.5
    local body = state.records[second.description]
    local expectedTop = body.ghost.top + state.records[second].offset * 0.5
    second.description:Hide()
    Check(body.ghost.displayTop == expectedTop, "closing journal body lost its moving parent's rendered offset")
    second.expanded = false
    NS.AddonListMotion.RebuildCollection(scroll)
    Check(body.ghost.group:IsPlaying(), "journal body was not retained for reopening")
    first.expanded, second.expanded = true, true
    first.description:Show()
    second.description:Show()
    second.top, second.description.top = 340, 320
    NS.AddonListMotion.RebuildCollection(scroll)
    Check(state.records[second].group:IsPlaying() and not body.ghost.group:IsPlaying(),
        "reopened journal body kept its closing copy under a moving header")
    NS.AddonListMotion.DisableOwner("native-journal")
end
CheckJournal()

local function CheckChannels()
    local panel, list = Frame(UIParent, true), Frame(UIParent, true)
    panel.ChannelList = list
    list.headerButtonPool, list.communityChannelButtonPool = {}, {}
    list.collapsed = {}
    function list:IsCollapsed(category) return self.collapsed[category] end
    local first, child, following = Row(list, {}, 400), Row(list, {}, 380), Row(list, {}, 360)
    function first:GetCategory() return "public" end
    function first:IsHeader() return true end
    function child:GetCategory() return "public" end
    function child:GetChannelID() return 1 end
    function following:GetCategory() return "voice" end
    function following:IsHeader() return true end
    list.buttons = { first, child, following }
    function list:Update()
        self.collapsed.public = true
        child:Hide(); child.top = nil
        following.top, self.buttons = 380, { first, following }
    end
    NS.CollapseCollections.TrackRoot(panel, "native-channels")
    list:Update()
    local state = NS.AddonListMotion.scrollStates[list]
    Check(state and state.records[following].group:IsPlaying(), "native channel completion did not animate")
    Check(state.records[child].ghost.group:IsPlaying(), "native channel rebuild erased the closing row")
    NS.AddonListMotion.DisableOwner("native-channels")
end
CheckChannels()

local function CheckLifecycleAndBudget()
    local list = List(UIParent, true)
    local hiddenHeader = Node({}, nil, 2)
    local child, following = Node({}, hiddenHeader), Node({})
    local c, tail = Row(list, child, 400), Row(list, following, 380)
    list.rows = { c, tail }
    NS.GenericWindows.trackContent(list, "offscreen-collapse")
    local state = NS.AddonListMotion.scrollStates[list]
    hiddenHeader.collapsed = true
    c:Hide(); c.top, c.node = nil, nil
    list:TriggerEvent("released", c, child)
    list.rows, tail.top = { tail }, 400
    list:TriggerEvent("layout")
    Check(state.records[tail].group and state.records[tail].group:IsPlaying() and state.records[c].ghost.group:IsPlaying(),
        "offscreen expanded ancestor was missing from the collapse snapshot")
    list:Hide()
    Check(not state.records[tail].group:IsPlaying() and not state.records[c].ghost.group:IsPlaying(),
        "hidden collection retained finite motion")
    list:Show(); list:Fire("OnShow")
    Check(state.hadSnapshot, "reopened collection did not rebuild its first snapshot")
    local frames, groups = #H.frames, #H.groups
    for _ = 1, 50 do list:TriggerEvent("layout") end
    Check(#H.frames == frames and #H.groups == groups, "warm native layouts allocate new render objects")
    function list:GetView() return nil end
    function list:GetDataProvider() error("uninitialized native view was read") end
    list:TriggerEvent("layout")
    Check(not state.hadSnapshot, "view teardown retained an initialized collapse snapshot")
    NS.GenericWindows.releaseContent("offscreen-collapse")
    for _, option in ipairs({ "menuAnimations", "reduceMotion" }) do
        local other = List(UIParent, true)
        local parent, child = Node({}, nil, 1), Node({})
        child.parent = parent
        other.rows = { Row(other, parent, 400), Row(other, child, 380) }
        NS.DB.theme[option] = option == "reduceMotion"
        frames, groups = #H.frames, #H.groups
        NS.GenericWindows.trackContent(other, option)
        Check(#H.frames == frames and #H.groups == groups, option .. " created collapse render objects while disabled")
        NS.GenericWindows.releaseContent(option)
        NS.Motion.combat, NS.DB.theme.menuAnimations, NS.DB.theme.reduceMotion = false, nil, nil
    end
end
CheckLifecycleAndBudget()

local function CheckOpeningAndTextures()
    local list = List(UIParent, true)
    local parent, child, nextNode = Node({}, nil, 1), Node({}), Node({})
    child.parent, parent.collapsed = parent, true
    local h, c, tail = Row(list, parent, 400), Row(list, child, 380), Row(list, nextNode, 380)
    h.StateIcon = Frame(h)
    local texture = c:CreateTexture()
    texture.kind, texture.texture = "Texture", 123
    function texture:GetTexCoord() return 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8 end
    function c:GetRegions() return self.label, texture end
    local nativeCreate = Frame
    local oldCreate = CreateFrame
    CreateFrame = function()
        local frame = nativeCreate()
        local createTexture = frame.CreateTexture
        function frame:CreateTexture()
            local result = createTexture(self)
            function result:SetTexCoord(...) self.coords = { ... } end
            return result
        end
        return frame
    end
    list.rows = { h, tail }
    NS.GenericWindows.trackContent(list, "opening-tree")
    parent.collapsed, tail.top, list.rows = false, 360, { h, c, tail }
    list:TriggerEvent("layout")
    local state = NS.AddonListMotion.scrollStates[list]
    local record = state.records[c]
    Check(record.group and record.group:IsPlaying() and record.alpha.ToAlpha == 0 and record.group.reverse,
        "native tree opening did not reveal children from the header")
    Check(state.records[tail].group:IsPlaying(), "opening did not move following native rows")
    local coords = record.ghost.textures[1].coords
    Check(coords and #coords == 8 and coords[3] == 0.3 and coords[8] == 0.8, "native rotated texture coordinates were not preserved")
    Check(record.translation.Duration == 0.150 and record.translation.Smoothing == "IN"
        and record.alpha.Duration == record.translation.Duration
        and state.records[h].rotation.Duration == record.translation.Duration,
        "rows, opacity and header must use the shared disclosure timing")
    record.group:Finish(); state.records[tail].group:Finish()
    parent.collapsed = true
    list:TriggerEvent("released", c, child)
    list.rows, tail.top = { h, tail }, 380
    list:TriggerEvent("layout")
    local closing = record.ghost
    Check(closing.group:IsPlaying() and closing.group.reverse
        and closing.move.Duration == record.translation.Duration
        and closing.move.Smoothing == record.translation.Smoothing,
        "the closing copy uses a different curve from the live row")
    closing.group.progress = 0.5
    local expectedTop = h.top - h.height
    local clipped = closing.targetTop + closing.move.y * 0.5 - expectedTop
    Check(clipped > 0, "fixture did not exercise the header clip")
    local expectedAlpha = closing.alpha.ToAlpha * 0.5 * (1 - clipped / c.height)
    parent.collapsed, list.rows, tail.top = false, { h, c, tail }, 360
    list:TriggerEvent("layout")
    Check(not closing.group:IsPlaying() and not closing.frame:IsShown(),
        "reopening left the closing copy visible")
    Check(c.top + record.offset == expectedTop and record.alpha.ToAlpha == expectedAlpha,
        "reopened row jumped from its closing position or opacity")
    record.group:Finish(); state.records[tail].group:Finish()
    local frames, groups = #H.frames, #H.groups
    for _ = 1, 5 do
        parent.collapsed = true
        list:TriggerEvent("released", c, child)
        list.rows, tail.top = { h, tail }, 380
        list:TriggerEvent("layout")
        record.ghost.group:Finish(); state.records[tail].group:Finish()
        parent.collapsed, list.rows, tail.top = false, { h, c, tail }, 360
        list:TriggerEvent("layout")
        record.group:Finish(); state.records[tail].group:Finish()
    end
    Check(#H.frames == frames and #H.groups == groups, "warm repeated disclosures allocate new render objects")
    NS.GenericWindows.releaseContent("opening-tree")
    CreateFrame = oldCreate
end
CheckOpeningAndTextures()

-- Reopening a window recaptures every row. Unchanged native art must cost
-- reads only; art changed while hidden must still reach the closing copy.
local function CheckWarmReopenCapture()
    local writes = 0
    local setters = { "SetText", "SetFont", "SetTextColor", "SetPoint", "ClearAllPoints", "SetSize", "SetAlpha",
        "Show", "Hide", "SetTexture", "SetAtlas", "SetVertexColor", "SetDesaturated" }
    local function CountWrites(copy)
        for _, list in ipairs({ copy.fonts, copy.textures }) do
            for _, region in ipairs(list) do
                for _, name in ipairs(setters) do
                    local native = region[name]
                    if native then region[name] = function(self, ...) writes = writes + 1 return native(self, ...) end end
                end
            end
        end
    end
    local function Reopen(root)
        root:Hide()
        root:Show()
        root:Fire("OnShow")
    end

    local list = List(UIParent, true)
    function list:GetEffectiveAlpha() return 1 end
    local parent, child = Node({}, nil, 1), Node({})
    child.parent = parent
    local c = Row(list, child, 380, "warm label")
    function c.label:GetEffectiveAlpha() return 1 end
    list.rows = { Row(list, parent, 400), c }
    NS.GenericWindows.trackContent(list, "warm-reopen")
    local copy = NS.AddonListMotion.scrollStates[list].records[c].ghost
    Check(copy and copy.fonts[1].text == "warm label", "generic reopen fixture did not capture its row")
    local guards = 0
    c.label.IsForbidden = function() guards = guards + 1 return false end
    CountWrites(copy)
    for _ = 1, 6 do Reopen(list) end
    Check(writes == 0, "reopening an unchanged list rewrote its closing copies")
    Check(guards <= 72, "reopened row repeated per-capture reads for every region")
    list:Hide()
    c.label.text, c.label.color = "changed while hidden", { 0.2, 0.6, 0.4, 1 }
    list:Show(); list:Fire("OnShow")
    Check(copy.fonts[1].text == "changed while hidden" and copy.fonts[1].color[2] == 0.6,
        "reopened list kept stale closing artwork")
    -- 2026-11-26 trace (FriendsFrame reopen): the show hook and the native
    -- layout of the same frame each walked the rows and recaptured every copy.
    -- A driven list takes one baseline per reopen, in either order.
    local walks, forEach = 0, list.ForEachFrame
    function list:ForEachFrame(callback) walks = walks + 1 return forEach(self, callback) end
    H.HoldJobs()
    for _ = 1, 4 do
        Reopen(list)
        list:TriggerEvent("layout")
        H.DrainJobs()
        H.HoldJobs()
    end
    print(("Four driven reopens with their native layout: %d row walks"):format(walks))
    Check(walks == 4, "a driven reopen walked and recaptured its rows twice")
    walks = 0
    list:Hide()
    list:Show()
    list:TriggerEvent("layout")
    list:Fire("OnShow")
    Check(walks == 1 and H.QueuedJobs() == 0, "a layout before the show hook did not take the reopen baseline")
    walks = 0
    list:Hide()
    c.label.text = "changed again while hidden"
    list:Show(); list:Fire("OnShow")
    Check(walks == 0 and H.QueuedJobs() == 1, "a driven reopen did not wait for its native layout")
    Check(H.DrainJobs() == 1 and walks == 1 and copy.fonts[1].text == "changed again while hidden",
        "a reopen without a native layout lost its next-frame baseline")
    H.HoldJobs()
    walks = 0
    Reopen(list)
    list:Hide()
    Check(H.QueuedJobs() == 0 and H.DrainJobs() == 0 and walks == 0, "a closed list kept its reopen baseline")
    H.HoldJobs()
    Reopen(list)
    NS.GenericWindows.releaseContent("warm-reopen")
    Check(H.QueuedJobs() == 0 and H.DrainJobs() == 0 and walks == 0, "a released list kept its reopen baseline")
    list.ForEachFrame = forEach

    local addons = Frame(UIParent, true)
    local addonBox = List(addons, true)
    addons.ScrollBox = addonBox
    local top = Node({})
    local group = Node({ category = "Group" }, top, 1)
    local entry = Node({ addonIndex = 1 }, group)
    local function Depth(node) return node.parent and node.parent:GetDepth() + 1 or 0 end
    top.GetDepth, group.GetDepth, entry.GetDepth = Depth, Depth, Depth
    local entryRow = Row(addonBox, entry, 380, "Addon title")
    entryRow.Title = entryRow.label
    addonBox.rows = { Row(addonBox, group, 400), entryRow }
    Check(NS.AddonListMotion.Attach(addons, "addon-reopen"), "AddOns reopen fixture could not attach")
    local addonCopy = NS.AddonListMotion.states[addons].records[entryRow].ghost
    Check(addonCopy and addonCopy.fonts[1].text == "Addon title", "AddOns reopen fixture did not capture its row")
    writes = 0
    CountWrites(addonCopy)
    for _ = 1, 6 do Reopen(addons) end
    Check(writes == 0, "reopening the unchanged AddOns list rewrote its closing copies")
    addons:Hide()
    entryRow.label.text = "Reloaded title"
    addons:Show(); addons:Fire("OnShow")
    Check(addonCopy.fonts[1].text == "Reloaded title", "reopened AddOns list kept a stale title")
    NS.AddonListMotion.DisableOwner("addon-reopen")
end
CheckWarmReopenCapture()

-- A provider can first become eligible for tree motion in its native layout
-- callback. Count actual row enumerations, including motion's ghost artwork.
do
    local changing = List(UIParent, false)
    local category = Node({ isCategory = true }, nil, 1)
    local child = Node({ entryID = 1 }, category)
    local header, entry = Row(changing, category, 100), Row(changing, child, 80, "before")
    changing.rows = { header, entry }
    local walks, visits = 0, 0
    function changing:ForEachFrame(fn)
        walks = walks + 1
        for _, row in ipairs(self.rows) do visits = visits + 1; fn(row) end
    end
    NS.ResultMotion.Track(changing, "provider-adoption")
    Check(walks == 0, "plain provider unexpectedly captured rows")
    changing.provider = { GetRootNode = function(self) return self end }
    changing:TriggerEvent("layout")
    print(("First native tree layout: %d row walks, %d row visits"):format(walks, visits))
    Check(walks == 1 and visits == 2, "adopting a result tree walked its rows twice in the same layout")
    local state = NS.AddonListMotion.scrollStates[changing]
    Check(state.hadSnapshot and NS.ContentMotion.records[changing].group:IsPlaying(),
        "first eligible layout lost its motion baseline or provider fade")
    entry.label.text, entry.top = "changed", 75
    changing:TriggerEvent("initialized", entry, child)
    changing:TriggerEvent("layout")
    Check(walks == 2 and visits == 4 and state.previous[child] == 75 and state.records[entry].ghost.fonts[1].text == "changed",
        "a later native layout missed the updated row text or position")
    changing:Hide()
    changing:TriggerEvent("layout")
    Check(walks == 2, "hidden layout walked rows")
    NS.ResultMotion.ReleaseOwner("provider-adoption")
    local eager = List(UIParent, true)
    eager.rows = { Row(eager, category, 100) }
    NS.ResultMotion.Track(eager, "eager-result")
    Check(NS.AddonListMotion.scrollStates[eager].hadSnapshot, "explicit adoption postponed a visible prepared tree")
    NS.ResultMotion.ReleaseOwner("eager-result")
end

local function CheckCopyGeometry()
    local list, parent = List(UIParent, true), Node({}, nil, 12)
    list.rows = { Row(list, parent, 300) }
    local rects, scalar, fileReads, deepWalks = 0, 0, 0, 0
    local secret, secretResult = {}, false
    local function NativeRect(region)
        region.left, region.top, region.width, region.height = 3.25, 221.75, 80.25, 14.5
        function region:GetRect()
            rects = rects + 1
            if self.noRect then return end
            if secretResult and self.withSecret then return self.left, secret, self.width, self.height end
            return self.left, self.top - self.height, self.width, self.height
        end
        for _, method in ipairs({ "GetLeft", "GetTop", "GetWidth", "GetHeight" }) do
            local old = region[method]
            region[method] = function(self) scalar = scalar + 1; return old(self) end
        end
    end
    for i = 1, 12 do
        local row = Row(list, Node({}, parent), 250)
        local tex = row:CreateTexture()
        tex.kind, tex.atlas = "Texture", "native-atlas"
        function tex:GetTexture() fileReads = fileReads + 1; return self.texture end
        NativeRect(row.label); NativeRect(tex)
        function row:GetRegions() return self.label, tex end
        local branch, edge = Frame(row), Frame(row)
        branch.children, row.children = { edge }, { branch }
        function edge:GetChildren() deepWalks = deepWalks + 1 end
        list.rows[#list.rows + 1] = row
    end
    local instructions = 0
    debug.sethook(function() instructions = instructions + 100 end, "", 100)
    NS.ResultMotion.Track(list, "row-copy-geometry")
    debug.sethook()
    print(("12 text/atlas rows: %d rectangles, %d geometry single reads, %d file reads, %d depth-limit child queries, %d VM")
        :format(rects, scalar, fileReads, deepWalks, instructions))
    Check(rects == 24 and scalar == 0 and fileReads == 0 and deepWalks == 0,
        "capturing visible row artwork used redundant geometry, atlas or child lookups")
    local row = list.rows[2]
    local copy = NS.AddonListMotion.scrollStates[list].records[row].ghost
    local saved = copy.regions[copy.fonts[1]]
    Check(saved.left == 3.25 and saved.top == -28.25 and saved.width == 80.25 and saved.height == 14.5
        and copy.textures[1].atlas == "native-atlas", "row snapshot changed fractional UI-unit geometry or atlas")
    local tex = select(2, row:GetRegions())
    tex.atlas, tex.texture = nil, 472
    row.label.left, row.label.top = 9.75, 220.5
    list:TriggerEvent("initialized", row, row.node)
    list:TriggerEvent("layout")
    Check(saved.left == 9.75 and saved.top == -29.5 and copy.textures[1].texture == 472 and fileReads == 1,
        "row snapshot missed new geometry or transition from atlas to file")
    row.label.noRect, row.label.left = true, 7.25
    list:TriggerEvent("initialized", row, row.node)
    list:TriggerEvent("layout")
    Check(scalar == 4 and saved.left == 7.25, "missing native rectangle lost individually readable geometry")
    local public = NS.Safety.Public
    NS.Safety.Public = function(value) return value ~= secret and public(value) end
    row.label.noRect, row.label.withSecret, secretResult = false, true, true
    list:TriggerEvent("initialized", row, row.node)
    list:TriggerEvent("layout")
    NS.Safety.Public = public
    Check(scalar == 4 and saved.shown == false, "restricted native geometry was reused or re-read piece by piece")
    NS.ResultMotion.ReleaseOwner("row-copy-geometry")
end
CheckCopyGeometry()

Check(H.ForeignWrites() == 0, "extended collapse paths changed native anchors or alpha")

print("Suite Blizzard collapse (" .. (arg[2] or "Mainline") .. "): " .. checks .. " checks passed")
