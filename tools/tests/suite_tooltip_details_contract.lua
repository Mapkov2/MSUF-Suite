local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Strict = Support.StrictSecrets(root)
local checks = 0
local function Check(value, message) assert(value, message); checks = checks + 1 end

-- Widgets for the module's own Edit Mode sample.
local function Widget()
    local w = { shown = true, points = {} }
    function w:SetSize(x, y) self.width, self.height = x, y end
    function w:EnableMouse() end
    function w:SetAllPoints() end
    function w:SetColorTexture() end
    function w:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function w:GetPoint(index) return unpack(self.points[index] or {}) end
    function w:GetNumPoints() return #self.points end
    function w:GetEffectiveScale() return self.scale or 2 end
    function w:ClearAllPoints() self.points = {} end
    function w:SetText(value) self.text = value end
    function w:SetFont(...) self.font = { ... } end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetShown(value) self.shown = value == true end
    function w:IsShown() return self.shown end
    function w:SetScript(name, handler) self[name] = handler end
    return w
end

local reported, movers = {}, {}
local S = {
    Public = function(value) return not Strict.IsSecret(value) and value ~= "secret" end,
    Text = function(value) return value end,
    Dispatch = Support.Dispatcher(reported),
    SetFont = function(w, ...) w:SetFont(...) end,
    RegisterOwnedMover = function(id, element, spec) movers[id] = { element = element, spec = spec } return true end,
}
S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value ~= "" and value or nil end
S.Finite = function(value) return S.Public(value) and type(value) == "number" and value == value end
S.CreateFrame, S.CreateTexture, S.CreateFontString = Widget, Widget, Widget
local modules = {}
S.Install = function(id, m) modules[id] = m end
local combat = false
local panelPositioner
local panelObservers = {}
local bridge = {
    ClassPack = function() return nil end,
    ClassTag = function() return nil end,
    SetUnitFrameTooltipPanelPositioner = function(positioner) panelPositioner = positioner end,
    SetUnitFrameTooltipPanelObserver = function(observer, key) panelObservers[key or "vitals"] = observer return true end,
    OwnsUnitFrameTooltip = function(tip) return tip._msufUnitTooltipOwner ~= nil end,
}
local NS = { Client = { modernEquipment = true }, HostBridge = bridge,
    IsSecret = Strict.IsSecret,
    Safety = { HookScript = Support.HookScript, IsForbidden = function(frame) return frame.forbidden == true end },
    IsCombatLocked = function() return combat end, Finish = function(callback, ...) return true, callback(...) end }
NS.Public, NS.PublicText, NS.Finite = S.Public, S.PublicText, S.Finite

-- hooksecurefunc as the client runs it: the global or table field becomes a
-- wrapper; holders of the original keep the original.
hooksecurefunc = function(owner, key, callback)
    if type(owner) == "string" then
        local original = _G[owner]
        _G[owner] = function(...) local a, b, c = original(...); key(...) return a, b, c end
        return
    end
    assert(owner ~= GameTooltip, "shared tooltip method hook is forbidden")
    local original = owner[key]
    owner[key] = function(...) original(...); callback(...) end
end

-- GameTooltip as addon code meets it.
UIParent = Widget()
UIParent.GetEffectiveScale = function() return 2 end
GetCursorPosition = function() return 200, 360 end
Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Mount = 10 }, TooltipDataLineType = { UnitName = 2 } }
local tooltip = { shown = false, lines = {}, scripts = {}, shows = 0, points = {} }
function tooltip:AddDoubleLine(left, right, ...) self.lines[#self.lines + 1] = { left, right, ... } end
function tooltip:IsShown() return self.shown end
function tooltip:Show()
    self.shows = self.shows + 1
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function tooltip:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function tooltip:HasScript() return true end
function tooltip:HookScript(name, callback)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end; callback(...) end
end
-- SetOwner clears the tooltip (OnTooltipCleared); SetAnchorType only moves
-- the current owner's anchor (ContainerFrame.lua, TooltipComparisonManager.lua).
function tooltip:SetOwner(owner, anchor, x, y)
    self.ownerCalls = (self.ownerCalls or 0) + 1
    self.owner, self.anchor, self.anchorX, self.anchorY = owner, anchor, x, y
end
function tooltip:SetAnchorType(anchor, x, y)
    self.anchorWrites = (self.anchorWrites or 0) + 1
    self.anchor, self.anchorX, self.anchorY = anchor, x, y
end
function tooltip:GetAnchorType() return self.anchor, self.anchorX, self.anchorY end
function tooltip:GetOwner() return self.owner end
function tooltip:GetPrimaryTooltipData() return self.primary end
function tooltip:GetPrimaryTooltipInfo() return self.primaryInfo end
function tooltip:IsProtected() return self.protected == true end
function tooltip:GetPoint(index) return unpack(self.points[index] or {}) end
function tooltip:GetNumPoints() return #self.points end
function tooltip:GetEffectiveScale() return self.scale or 2 end
function tooltip:ClearAllPoints() self.points = {} end
function tooltip:SetPoint(...) self.points[#self.points + 1] = { ... } end
function tooltip:RefreshDataNextUpdate() error("addon code wrote GameTooltip's update fields") end
function tooltip:GetUnit() error("GetUnit tests the tooltip GUID, which can be secret") end
function tooltip:GetProcessingTooltipInfo() return self.processingInfo end
function tooltip:SetMountBySpellID() end
GameTooltip = tooltip
BuffFrameTooltip = setmetatable({ points = {} }, { __index = tooltip })
local health = { alpha = 1 }
function health:GetAlpha() return self.alpha end
function health:SetAlpha(value) self.alpha = value end
GameTooltipStatusBar = health
local nameText = {}
function nameText:SetText(value) self.text = value end
GameTooltipTextLeft1 = nameText
function tooltip:GetLeftLine(index) return index == 1 and nameText or nil end
GameTooltip_SetDefaultAnchor = function(t, parent)
    t:SetOwner(parent, "ANCHOR_NONE")
    if GameTooltipDefaultContainer then t.points = { { "BOTTOMRIGHT", GameTooltipDefaultContainer, "BOTTOMRIGHT", 0, 0 } } end
end

-- Units, auras, inspect.
local guids = { player = "GUID-player", party1 = "GUID-party1", party1target = "GUID-me" }
local secretIdentity, secretAuras, secretSlot = false, false, false
UnitGUID = function(unit) return guids[unit] or ("GUID-" .. unit) end
C_Secrets = {
    ShouldUnitIdentityBeSecret = function() return secretIdentity end,
    ShouldAurasBeSecret = function() return secretAuras end,
    -- secretSlot: true or a secret for every slot, or a set of the secret slots.
    ShouldUnitAuraSlotBeSecret = function(_, slot)
        if type(secretSlot) == "table" and not Strict.IsSecret(secretSlot) then return secretSlot[slot] == true end
        return secretSlot
    end,
}
canaccesstable = function(value) return not (type(value) == "table" and value.blocked) end
local auras, auraReads, slotQueries = {}, 0, 0
local function RequireAuraAccess(api)
    if Strict.IsSecret(secretAuras) or secretAuras ~= false then
        error(api .. "(): Auras cannot be accessed when secret while tainted by 'MSUF_Suite'")
    end
end
C_UnitAuras = {
    GetAuraSlots = function(_, filter, batch, continuation)
        slotQueries = slotQueries + 1
        RequireAuraAccess("GetAuraSlots")
        assert(filter == "HELPFUL" and batch == 32, "mount scan used another filter or page size")
        local first, slots = (continuation or 0) + 1, {}
        for index = first, math.min(#auras, first + batch - 1) do slots[#slots + 1] = index end
        local last = first + #slots - 1
        return last < #auras and last or nil, unpack(slots)
    end,
    GetAuraDataBySlot = function(_, slot)
        RequireAuraAccess("GetAuraDataBySlot")
        auraReads = auraReads + 1
        return auras[slot]
    end,
}
local mountName, collectedValue = "Hovered mount", false
C_MountJournal = {
    GetMountFromSpell = function(spell) return spell == 321 and 7 or spell == 99 and 9 or nil end,
    GetMountInfoByID = function() return mountName, 321, 1, false, true, 1, false, false, nil, false, collectedValue end,
}
local inspectRequests, now = 0, 1000
local timers = {}
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay = delay, callback = callback } end }
GetTime = function() return now end
local inspectable = true
CanInspect = function() return inspectable end
UnitIsDeadOrGhost = function() return false end
local inspectRaises = false
NotifyInspect = function()
    if inspectRaises then error("NotifyInspect raised") end
    inspectRequests = inspectRequests + 1
end
-- Another addon or the Inspect window asking the server, through the same API.
local function Foreign(unit)
    NotifyInspect(unit)
    inspectRequests = inspectRequests - 1
end
ClearInspectPlayer = function() end
local inspectLevel = 180
C_PaperDollInfo = { GetInspectItemLevel = function() return inspectLevel end }
GetAverageItemLevel = function() return 600, 610, 620 end
GetGuildInfo = function() return "guild", "Officer" end
UnitIsUnit = function(a, b) return a == b or a == "party1target" and b == "player" end
UnitIsPlayer = function() return true end
UnitName = function(unit)
    if unit == "party1target" then return "My player" end
    if unit == "party2" then return "Far", "OtherRealm" end
    return "Plain name"
end
UnitExists = function(unit) return unit:find("target$") ~= nil end
C_Item = { GetItemInfo = function() return "item", "link", 4, 100, nil, nil, nil, 200, nil, 1234 end }
C_Spell = { GetSpellTexture = function() return 4321 end }
IsShiftKeyDown = function() return tooltip.shift == true end
local tooltips = Support.TooltipFixture(root, S, NS)
Support.LoadTooltipPositions(root, NS)
local mountReaderPath = root .. "/MSUF_Suite/Core/UnitMount.lua"
assert(loadfile(mountReaderPath))("test", NS)
local private = {}
local comparisonMoves = 0
private.TooltipComparisonLayout = { OwnerMoved = function(frame)
    if frame == tooltip then comparisonMoves = comparisonMoves + 1 end
end }
-- The card owns the corner hold (it knows the header and bar reach); here it adds none.
local heldCorners = 0
private.ItemTooltipCard = { HoldCorner = function(frame, point, x, y, nativeAnchor, place, relative, relativePoint)
    heldCorners = heldCorners + 1
    return place(frame, point, relativePoint or point, x, y, nativeAnchor, relative)
end }
NS.Suite = S
NS.AppearancePrimitives = { CombatGate = { Initialize = function() return {} end } }
NS.TooltipAppearance = { defaults = {} }
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite", NS)
local previousSuite = MSUFSuite
MSUFSuite = NS
assert(loadfile(root .. "/MSUF_Suite_Tooltips/Bootstrap.lua"))("MSUF_Suite_Tooltips", private)
MSUFSuite = previousSuite
for _, file in ipairs({ "TooltipVisibility.lua", "TooltipIDs.lua", "TooltipBorder.lua", "TooltipHiddenLines.lua", "TooltipDetailText.lua",
    "TooltipUnitDetails.lua", "TooltipDetails.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Tooltips/" .. file))("test", private)
end
local m = modules.tooltipDetails
m.active, m.events = true, {}
m.config = { guildRank = true, target = true, selfTarget = true, itemLevel = true, inspectHovered = false,
    hideHealth = true, maxStack = true, iconID = true, ownedMount = true, titles = true, unitMount = false,
    unitMountOwned = false, anchor = 2, cursorX = 19, cursorY = 23, growth = 3, fixedX = -24, fixedY = 24 }
NS.Dispatch = S.Dispatch
m.context = Support.ModuleTimers(root, S, NS)("tooltipDetails", m, {
    Event = function(_, event, callback) m.events[event] = callback end,
    RemoveEvent = function(_, event) m.events[event] = nil end })
m:Enable()
m:Enable()
m:RegisterMovers() -- the controller registers movers after Enable
Check(#tooltips.post[Enum.TooltipDataType.Unit] == 1 and #tooltips.post[Enum.TooltipDataType.Item] == 1
    and #(tooltips.post.ALL or {}) == 1 and not next(tooltips.pre), "tooltip details registered twice or used a line pre-call")

-- One native unit build: Blizzard's name line first, then the post-calls,
-- then Show(). Blizzard's line data is read only.
local function Data(unit)
    local line = { type = Enum.TooltipDataLineType.UnitName, unitToken = unit, lineIndex = 1, leftText = "Title Name" }
    return { type = Enum.TooltipDataType.Unit, lines = { setmetatable({}, { __index = line, __newindex = function(_, key)
        error("tooltip line data was written: " .. tostring(key))
    end }) } }
end
local function Build(unit)
    tooltip.lines, tooltip.tooltipType = {}, Enum.TooltipDataType.Unit
    tooltip.primary = Data(unit)
    tooltips.Run(Enum.TooltipDataType.Unit, tooltip, tooltip.primary)
    tooltip:Show()
end
local function Leave() tooltip:Hide() end
local function LineValue(label)
    for _, line in ipairs(tooltip.lines) do if line[1] == label then return line[2], line end end
end

-- Guild rank, target and the plain item level paths send no request.
Build("party1")
Check(LineValue("Guild rank") == "Officer" and LineValue("Target") == "<You> My player" and health.alpha == 0,
    "guild rank, target or hidden health bar missing")
local _, targetLine = LineValue("Target")
Check(targetLine[8] == .2, "a target that is you was not highlighted")
Check(inspectRequests == 0 and not LineValue("Item level"),
    "item level of another player sent an inspect request without the opt-in")
Leave()
Check(health.alpha == 1, "the health bar did not come back when the tooltip hid")
Build("player")
Check(LineValue("Item level") == "610", "own item level missing")
Leave()
-- The Inspect window loads on demand; its unit's level follows INSPECT_READY.
InspectFrame = { shown = true, unit = "party1" }
function InspectFrame:IsShown() return self.shown end
Build("party1")
Check(not LineValue("Item level"), "the Inspect window's level showed before INSPECT_READY")
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-other")
Leave(); Build("party1")
Check(not LineValue("Item level"), "another GUID completed the Inspect window's level")
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-party1")
Leave(); Build("party1")
Check(LineValue("Item level") == "180" and inspectRequests == 0, "the Inspect window's level missing")
Foreign("party1")
Leave(); Build("party1")
Check(not LineValue("Item level"), "a new inspect request kept the old readiness")
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-party1")
combat = true
Leave(); Build("party1")
Check(LineValue("Item level") == "180", "combat hid the Inspect window's level")
combat = false
Leave()
InspectFrame.shown, InspectFrame.unit = false, nil

-- Hovered players' item levels are a separate, confirmed opt-in that sends a
-- request on every hover, without a key.
m.config.inspectHovered = true
m:Refresh()
now = 1010
Build("party2")
Check(inspectRequests == 1 and m.pendingInspect.guid == "GUID-party2", "an eligible hover did not request once")
Check(not m.events.MODIFIER_STATE_CHANGED, "hovered inspect still listens for a key")
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, Data("party2"))
Check(inspectRequests == 1, "a rebuild duplicated the request")
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-other")
Check(m.pendingInspect, "an unrelated completion consumed the pending hover")
local shows = tooltip.shows
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-party2")
Check(LineValue("Item level") == "180" and not m.pendingInspect and tooltip.shows == shows + 1,
    "the hover completion did not paint and size its level")
Build("party2")
Check(inspectRequests == 1 and LineValue("Item level") == "180", "the completed hover was not cached")
Leave()
combat = true
Build("party2")
Check(inspectRequests == 1 and LineValue("Item level") == "180", "combat lost a verified public inspect result")
Leave()
secretIdentity = true
Build("party2")
Check(not LineValue("Item level"), "a restricted identity reused public inspect data")
Leave()
combat, secretIdentity = false, false
-- A token that now names another unit: the next build is for that unit.
now = 1020
Build("swapA")
Check(inspectRequests == 2, "a second identity was not inspected")
Leave(); Build("swapB")
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-swapA")
Check(not LineValue("Item level") or LineValue("Item level") ~= "180", "a stale unit's level reached another unit")
Leave()
-- Quiet period after any request: one delayed attempt, cancelled by others.
now = 1022
Build("delayed")
-- The module's waits are context timers (ctx:After keeps one handle per
-- function); the retry is the one After handle.
local function RetryHandle()
    for _, handle in pairs(m.context.timers) do
        if handle.Start and handle.Pending then return handle end
    end
end
-- Every native wait in flight runs once time reached it; a context wait
-- that a restart moved arms again for the rest.
local function RunDue()
    local queued = timers
    timers = {}
    for _, entry in ipairs(queued) do entry.callback() end
end
local retry = RetryHandle()
Check(retry and retry:Pending() and retry.due == now + 3 and inspectRequests == 2,
    "a hover inside the quiet period did not wait once")
Build("delayed")
Check(retry.due == 1025, "the same hover scheduled a second retry")
now = 1025
RunDue()
Check(inspectRequests == 3 and m.pendingInspect.guid == "GUID-delayed", "the delayed attempt did not request")
Foreign("external")
Check(not m.pendingInspect, "a foreign request did not take over the inspect buffer")
Leave()
now = 1027
Build("quiet")
retry = RetryHandle()
Check(retry:Pending(), "the quiet hover did not wait")
ClearInspectPlayer()
Check(not retry:Pending(), "a foreign clear did not cancel the delayed hover")
Leave()
-- Native or foreign inspect activity and restrictions suppress requests; combat does not.
now = 1100
InspectFrame.shown = true
Build("native")
Check(inspectRequests == 3, "the open Inspect window did not suppress requests")
InspectFrame.shown = false
Leave()
PlayerSpellsFrame = { IsInspecting = function() return true end }
Build("talents")
Check(inspectRequests == 3, "the inspected talent window did not suppress requests")
PlayerSpellsFrame = nil
Leave()
combat = true
Build("fighter")
Check(inspectRequests == 4 and m.pendingInspect and m.pendingInspect.guid == "GUID-fighter",
    "combat did not inspect a hovered player")
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-fighter")
Check(LineValue("Item level") == "180", "combat dropped a completed hover inspect")
combat = false
Leave()
inspectable = false
Build("far")
Check(inspectRequests == 4, "an uninspectable unit was inspected")
inspectable = true
Leave()
secretIdentity = true
Build("hidden")
Check(inspectRequests == 4, "a restricted identity was inspected")
secretIdentity = false
Leave()
-- Restricted values, timeouts and the bounded cache.
now = 1110
Build("restricted")
inspectLevel = "secret"
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-restricted")
Check(not LineValue("Item level"), "a restricted inspected value was displayed")
inspectLevel = 180
Leave()
now = 1200
Build("timeout")
now = 1211
m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-timeout")
Check(not LineValue("Item level") and not m.pendingInspect, "an expired response was accepted")
Leave()
for i = 1, 17 do
    now = 1300 + i * 6
    Build("bounded" .. i)
    m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-bounded" .. i)
    Leave()
end
local before = inspectRequests
now = 1410
Build("bounded1")
Check(inspectRequests == before + 1, "the cache kept an evicted identity")
Leave()
-- One real attempt per continuous hover, even without a response.
now = 1500
Build("silent")
local attempts = inspectRequests
for _, t in ipairs({ 1511, 1530, 1560 }) do now = t; tooltips.Run(Enum.TooltipDataType.Unit, tooltip, Data("silent")) end
Check(inspectRequests == attempts, "a continuous hover requested again")
Leave()
now = 1566
Build("silent")
Check(inspectRequests == attempts + 1, "a fresh hover could not request again")
Leave()
-- A NotifyInspect that raises is reported and leaves neither its request
-- nor the own-request mark behind: a later request of the same unit by
-- another addon still takes over the shared buffer.
now = 1700
local errors = #reported
inspectRaises = true
Build("broken")
inspectRaises = false
Check(#reported == errors + 1 and m.issuingInspect == nil and not m.pendingInspect,
    "a raising inspect request kept its own-request mark or its request")
m.inspectAttempted = nil
Foreign("broken")
Check(m.inspectAttempted, "a foreign request after a raising one was taken for the Suite's own")
Leave()
reported[#reported] = nil
m.config.inspectHovered = false

-- Names without titles: the name line's text, never the line data.
m.config.titles = false
Build("party2")
Check(nameText.text == "Far-OtherRealm", "a name without titles lost its realm")
Leave()
UnitName = function() return "secret" end
nameText.text = nil
Build("party3")
Check(nameText.text == nil, "a secret name reached the tooltip")
UnitName = function(unit) return unit == "party1target" and "My player" or "Plain name" end
Leave()
m.config.titles = true

-- Mounts: read once per hovered identity, in combat too, without UNIT_AURA.
m.config.guildRank, m.config.target, m.config.itemLevel = false, false, false
m.config.unitMount, m.config.unitMountOwned = true, true
auras = { { spellId = 21 }, { spellId = 321 }, { spellId = 999 } }
auraReads = 0
Build("mouseover")
Check(auraReads == 2 and LineValue("Mount") == "Hovered mount" and LineValue("Mount collection") == "Not collected"
    and not m.events.UNIT_AURA, "the hovered mount or its collection state is wrong")
Build("mouseover")
Check(auraReads == 2 and #tooltip.lines == 2, "a rebuild rescanned the unit or duplicated lines")
guids.mouseover = "GUID-other-mount"
auras = {}
Build("mouseover")
Check(auraReads == 2 and #tooltip.lines == 0, "a new identity kept another unit's mount")
guids.mouseover = nil
Leave()
auras = { { spellId = 321 } }
collectedValue = true
Build("mouseover")
Check(auraReads == 3 and LineValue("Mount collection") == "Collected", "a new hover did not read once")
Leave()
for _, value in ipairs({ "secret", "invalid", nil }) do
    collectedValue = value
    Build("mouseover")
    Check(#tooltip.lines == 1, "an unknown collection state was shown as not collected")
    Leave()
end
collectedValue = false
m.config.unitMountOwned = false
Build("mouseover")
Check(#tooltip.lines == 1 and LineValue("Mount"), "the mount name switch did not act alone")
Leave()
m.config.unitMount, m.config.unitMountOwned = false, true
Build("mouseover")
Check(#tooltip.lines == 1 and LineValue("Mount collection"), "the collection switch did not act alone")
Leave()
m.config.unitMount = true
before = auraReads
combat = true
Build("mouseover")
Check(auraReads == before + 1 and LineValue("Mount") == "Hovered mount", "combat hid a readable hovered mount")
combat = false
Leave()
before = auraReads
secretIdentity = true
Build("mouseover")
Check(auraReads == before and #tooltip.lines == 0, "a restricted identity reached the aura scan")
secretIdentity = false
Leave()
-- When auras are secret (combat, encounter, M+, PvP), GetAuraSlots raises (RequiresUnitAuraAccess).
-- Neither UnitMount nor UnitMount.Read may call GetAuraSlots, and the restricted hover must not poison the cache.
local queriesBefore, errorsBefore = slotQueries, #reported
secretAuras, combat, auras = true, true, { { spellId = 321 } }
Build("mouseover")
Check(slotQueries == queriesBefore and #reported == errorsBefore and #tooltip.lines == 0,
    "secret auras called GetAuraSlots or displayed a mount")
-- Once auras become public again on the same hovered identity, the mount is read and shown.
secretAuras, combat = false, false
Build("mouseover")
Check(slotQueries == queriesBefore + 1 and LineValue("Mount") == "Hovered mount",
    "a restricted hover poisoned the mount cache after auras became public")
Leave()
-- While general auras are public, an individual always-secret slot is skipped unread and a later public mount still counts.
before = auraReads
secretSlot, auras = { [1] = true, [2] = true }, { { spellId = 21 }, { spellId = 21 }, { spellId = 321 } }
Build("mouseover")
Check(auraReads == before + 1 and LineValue("Mount") == "Hovered mount", "a secret slot hid a later public mount")
Leave()
before, secretSlot = auraReads, true
Build("mouseover")
Check(auraReads == before and #tooltip.lines == 0, "a secret slot was read")
secretAuras, secretSlot, auras = false, false, { { spellId = 321 } }
Leave()
auras = { { spellId = "secret" } }
Build("mouseover")
Check(#tooltip.lines == 0, "a secret spell ID reached the mount journal")
Leave()
auras = { { blocked = true } }
Build("mouseover")
Check(#tooltip.lines == 0, "an inaccessible aura table was used")
Leave()
auras = {}
for i = 1, 129 do auras[i] = { spellId = 21 } end
auras[129] = { spellId = 321 }
before = auraReads
Build("mouseover")
Check(auraReads == before + 129 and #tooltip.lines == 2, "a mount behind the first pages was missed")
Leave()
local slots = C_UnitAuras.GetAuraSlots
C_UnitAuras.GetAuraSlots = function() return 1, 1 end
auras = { { spellId = 21 } }
before = auraReads
Build("mouseover")
Check(auraReads == before + 2 and #tooltip.lines == 0, "a page that does not progress was scanned forever")
C_UnitAuras.GetAuraSlots = slots
Leave()
local getSlot = C_UnitAuras.GetAuraDataBySlot
C_UnitAuras.GetAuraDataBySlot = function() error("aura access refused") end
auras = { { spellId = 321 } }
Build("mouseover")
Build("mouseover")
Check(#tooltip.lines == 0 and #reported == 1, "a raising aura read was swallowed or repeated")
C_UnitAuras.GetAuraDataBySlot = getSlot
Leave()
reported = {}
S.Dispatch = Support.Dispatcher(reported)
mountName = "secret"
Build("mouseover")
Check(#tooltip.lines == 0, "a secret mount name was displayed")
mountName = "Hovered mount"
Leave()
Build("mouseover")
before = auraReads
m:Refresh()
Build("mouseover")
Check(auraReads == before + 1, "a settings refresh kept the hover cache")
Leave()

-- Both reader entry points expose only a public aura instance to Inspect.
do
    local originalType, originalNumber, originalString, originalSecret = type, tonumber, tostring, issecretvalue
    Strict.Install()
    Strict.GUARD_NAMES.falsy.Public = true
    local stopWatch = Strict.Watch(mountReaderPath, { strict = true })
    auras = { { spellId = 321, auraInstanceID = 42 } }
    local function CheckMountMetadata(name, collected, instanceID)
        Check(name == "Hovered mount" and collected == false and instanceID == 42,
            "shared mount reader did not return the public aura instance")
    end
    CheckMountMetadata(NS.UnitMount.Read("target"))
    CheckMountMetadata(NS.UnitMount.FromAura(auras[1]))
    auras[1].auraInstanceID = Strict.New("number")
    local name, collected, instanceID = NS.UnitMount.FromAura(auras[1])
    Check(name == "Hovered mount" and collected == false and instanceID == nil,
        "a restricted aura instance escaped the shared reader")
    local inaccessibleAura = setmetatable({ blocked = true }, {
        __index = function() error("indexed an inaccessible aura table") end,
    })
    Check(NS.UnitMount.FromAura(inaccessibleAura) == nil and NS.UnitMount.FromAura(Strict.New("table")) == nil,
        "incremental mount matching accessed restricted aura data")
    secretAuras = true
    Check(NS.UnitMount.Read("target") == nil, "UnitMount.Read called GetAuraSlots while auras were secret")
    secretAuras = Strict.New("boolean")
    Check(NS.UnitMount.Read("target") == nil, "a secret aura restriction predicate allowed GetAuraSlots")
    secretAuras = false
    secretSlot = Strict.New("boolean")
    Check(NS.UnitMount.Read("target") == nil, "a secret slot predicate let its slot be read")
    secretSlot = false
    C_UnitAuras.GetAuraSlots = function() return Strict.New("number"), 1 end
    Check(NS.UnitMount.Read("target") == nil, "a secret continuation token allowed a full scan")
    C_UnitAuras.GetAuraSlots = slots
    local violations = stopWatch()
    Check(#violations == 0, "mount reader used secret operands: " .. table.concat(violations, ", "))
    type, tonumber, tostring, issecretvalue = originalType, originalNumber, originalString, originalSecret
end

-- Item, spell and mount journal tooltips.
tooltip.lines = {}
tooltips.Run(Enum.TooltipDataType.Item, tooltip, { id = 4 })
Check(LineValue("Maximum stack") == "200" and LineValue("Item icon ID") == "1234", "item details missing")
tooltips.Run(Enum.TooltipDataType.Spell, tooltip, { id = 10 })
Check(LineValue("Spell icon ID") == "4321", "spell icon ID missing")
tooltip.lines = {}
tooltips.Run(Enum.TooltipDataType.Item, tooltip, { id = "secret" })
Check(#tooltip.lines == 0, "restricted item data was displayed")
shows = tooltip.shows
tooltip.processingInfo = { getterName = "GetMountBySpellID", getterArgs = { 99 } }
tooltips.Run(Enum.TooltipDataType.Mount, tooltip, { id = 999 })
Check(LineValue("Mount collection") and tooltip.shows == shows,
    "mount post-call must add collection before native sizing without recursive Show")

-- Anchors: cursor offsets need ANCHOR_CURSOR_RIGHT; corners keep inward
-- offsets. Blizzard's GameTooltip_SetDefaultAnchor makes the one SetOwner
-- call: a second one from the post-hook would clear the tooltip in the middle
-- of the caller's build.
tooltip.ownerCalls = 0
GameTooltip_SetDefaultAnchor(tooltip, UIParent)
Check(tooltip.ownerCalls == 1 and tooltip.owner == UIParent and tooltip.anchor == "ANCHOR_CURSOR_RIGHT"
    and tooltip.anchorX == 19 and tooltip.anchorY == 23 and not tooltip.points[1],
    "cursor anchor offsets missing, or the anchor hook set the owner again")
m.config.anchor = 3
tooltip.ownerCalls = 0
GameTooltip_SetDefaultAnchor(tooltip, UIParent)
local point = tooltip.points[1]
Check(tooltip.ownerCalls == 1 and tooltip.anchor == "ANCHOR_NONE" and #tooltip.points == 1,
    "the fixed corner set the owner again")
Check(point[1] == "TOPRIGHT" and point[4] == -24 and point[5] == -24, "a top corner placed the tooltip off screen")
Check(heldCorners == 1, "the fixed corner bypassed the card's corner hold")
m.config.growth = 2
GameTooltip_SetDefaultAnchor(tooltip, UIParent)
point = tooltip.points[1]
Check(point[1] == "BOTTOMLEFT" and point[4] == 24 and point[5] == 24, "a left corner placed the tooltip off screen")
local owner = {}
tooltip._msufUnitTooltipOwner = owner
tooltip:SetOwner(owner, "ANCHOR_RIGHT")
local primary = { id = 4 }
tooltip.primary = primary
local ownerCalls = tooltip.ownerCalls
local beforeMove = comparisonMoves
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(tooltip.anchor == "ANCHOR_NONE" and tooltip.points[1][1] == "BOTTOMLEFT"
    and tooltip.ownerCalls == ownerCalls and tooltip.owner == owner, "an explicit owner or stale unit marker bypassed the shared anchor")
Check(comparisonMoves == beforeMove + 1, "the new fixed item position did not notify the comparison layout")
local placements = tooltip.points
do
    local oldHold, oldVitals, types = private.ItemTooltipCard.HoldCorner, private.TooltipVitals, Enum.TooltipDataType
    local depth, reads, get, moves = 0, 0, tooltip.GetPoint, comparisonMoves
    local priorLock = private.IsCombatLocked
    private.IsCombatLocked = NS.IsCombatLocked
    private.TooltipVitals = { Depth = function() return depth end }
    types.UnitAura, types.PetAction, types.Totem, types.Flyout, types.Macro = 101, 102, 103, 104, 105
    assert(loadfile(root .. "/MSUF_Suite_Tooltips/ItemTooltipCard.lua"))("test", private)
    types.UnitAura, types.PetAction, types.Totem, types.Flyout, types.Macro = nil, nil, nil, nil, nil
    local card = private.ItemTooltipCard
    tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
    tooltip.GetPoint = function(self, index) reads = reads + 1 return get(self, index) end
    card.ReachChanged(tooltip)
    Check(reads == 1 and placements == tooltip.points, "unchanged corner read GetPoint twice or repainted")
    local originalY = placements[1][5]
    depth = 13
    card.ReachChanged(tooltip)
    Check(tooltip.points[1][5] == originalY + depth, "a deeper card kept the old corner")
    tooltip:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 0, 0)
    card.ReachChanged(tooltip)
    Check(#tooltip.points == 1, "a second native point survived the reach update")
    tooltip.points[1][3] = "TOP"
    card.ReachChanged(tooltip)
    Check(tooltip.points[1][3] == "BOTTOMLEFT", "wrong relative point not repaired")
    tooltip.points[1][4] = tooltip.points[1][4] + 50
    local moved = tooltip.points
    depth = 0
    card.ReachChanged(tooltip)
    Check(tooltip.points == moved, "reclaimed a tooltip moved by a different owner")
    tooltip.GetPoint, tooltip.points = get, placements
    private.ItemTooltipCard.HoldCorner, private.TooltipVitals = oldHold, oldVitals
    comparisonMoves, private.IsCombatLocked = moves, priorLock
end
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(tooltip.points == placements and comparisonMoves == beforeMove + 1, "a stable fixed anchor rewrote geometry")
do
    local probes, previous = 0, NS.HasSecretValues
    NS.HasSecretValues = function(...)
        probes = probes + 1
        for i = 1, select("#", ...) do
            if not S.Public(select(i, ...)) then return true end
        end
        return false
    end
    tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
    Check(probes == 1 and tooltip.points == placements, "fixed anchor did not check its tuple in one probe")
    for i = 1, 5 do
        local old = placements[1][i]
        placements[1][i] = Strict.New(i >= 4 and "number" or "string")
        tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
        Check(tooltip.points == placements and comparisonMoves == beforeMove + 1, "secret anchor changed geometry")
        placements[1][i] = old
    end
    NS.HasSecretValues = previous
end
tooltip:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 0, 0)
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(#tooltip.points == 1 and tooltip.points[1][1] == "BOTTOMLEFT", "an extra native point survived the shared anchor")
tooltip:SetOwner(owner, "ANCHOR_RIGHT")
tooltips.Run(Enum.TooltipDataType.Item, tooltip, { id = 9 })
Check(tooltip.anchor == "ANCHOR_RIGHT", "an appended tooltip moved the primary tooltip")
combat, tooltip.protected = true, true
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(tooltip.anchor == "ANCHOR_RIGHT", "the shared anchor moved a protected tooltip in combat")
tooltip.protected = false
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(tooltip.anchor == "ANCHOR_NONE", "an unprotected tooltip lost the shared anchor in combat")
combat = false
-- The cursor anchor also moves an item whose comparisons Blizzard placed
-- beside the native owner, so the comparison layout must hear about it.
m.config.anchor = 2
tooltip:SetOwner(owner, "ANCHOR_RIGHT")
beforeMove = comparisonMoves
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(tooltip.anchor == "ANCHOR_CURSOR_RIGHT" and comparisonMoves == beforeMove + 1,
    "the cursor anchor moved an item without notifying the comparison layout")
tooltips.Run(Enum.TooltipDataType.Item, tooltip, primary)
Check(comparisonMoves == beforeMove + 1, "a stable cursor anchor notified the comparison layout again")
m.config.anchor = 3
BuffFrameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
BuffFrameTooltip.primary = { id = 8 }
tooltips.Run(7, BuffFrameTooltip, BuffFrameTooltip.primary)
Check(BuffFrameTooltip.anchor == "ANCHOR_NONE" and BuffFrameTooltip.points[1][1] == "BOTTOMLEFT",
    "Forever's dedicated buff tooltip used a different anchor")
local panel = Widget()
panelPositioner(panel)
Check(panel.points[1][1] == "BOTTOMLEFT" and panel.points[1][4] == 24 and panel.points[1][5] == 24,
    "the MSUF unit panel did not share the configured corner and offsets")
panel.scale = 1
panelPositioner(panel)
Check(panel.points[1][4] == 48 and panel.points[1][5] == 48, "a scaled unit panel changed the on-screen fixed offsets")
tooltip._msufUnitTooltipOwner = nil
S.editMode = true
m:Refresh()
local spec = movers.tooltipDetails.spec
Check(m.preview:IsShown() and spec.getFrame() == m.preview and spec.isEnabled() and spec.point() == "BOTTOMLEFT",
    "the fixed corner lacks its own Edit Mode sample")
point = m.preview.points[1]
Check(point[1] == "BOTTOMLEFT" and point[4] == 24 and point[5] == 24, "the sample ignored the inward corner offsets")
local origin = { fixedX = -24, fixedY = 24 }
spec.capture(origin)
Check(origin.fixedX == 24 and origin.fixedY == 24, "a drag did not start from the shown offsets")
Check(spec.place(40, 30) and m.preview.points[1][4] == 40, "the drag preview ignored its offsets")
m.config.anchor = 2
m:Refresh()
Check(not m.preview:IsShown() and not spec.isEnabled(), "the cursor anchor kept the fixed corner mover")
panelPositioner(panel)
Check(panel.points[1][1] == "BOTTOMLEFT" and panel.points[1][4] == 238 and panel.points[1][5] == 406,
    "the unit tooltip used a different cursor corner or offsets, or missed UI scale")
m.config.cursorPoint = 3
panelPositioner(panel)
Check(panel.points[1][1] == "TOPRIGHT" and panel.points[1][4] == 162 and panel.points[1][5] == 314,
    "the unit tooltip ignored the anchor point at the cursor")
m.config.cursorPoint = nil
m.config.anchor = 1
m:Refresh()
local defaultContainer = Widget()
GameTooltipDefaultContainer = defaultContainer
defaultContainer:SetPoint("RIGHT", UIParent, "RIGHT", -9, 30)
local unitData = Data("party1")
tooltip.primary = unitData
local function BuildAtCoreAnchor()
    tooltip:SetOwner(UIParent, "ANCHOR_NONE")
    tooltip:ClearAllPoints()
    tooltip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 16)
end
BuildAtCoreAnchor()
tooltip._msufUnitTooltipOwner = owner
ownerCalls = tooltip.ownerCalls
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, unitData)
point = tooltip.points[1]
Check(point[1] == "TOPRIGHT" and point[2] == defaultContainer and point[3] == "TOPRIGHT"
    and point[4] == 0 and point[5] == 0 and tooltip.ownerCalls == ownerCalls,
    "in Blizzard mode the MSUF Unit Frame kept its private fixed anchor")
panelPositioner(panel)
Check(panel.points[1][1] == point[1] and panel.points[1][2] == point[2] and panel.points[1][3] == point[3],
    "the MSUF panel did not match the native tooltip corner")
BuildAtCoreAnchor()
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, Data("player"))
Check(tooltip.points[1][2] == UIParent, "appended unit data moved the primary in Blizzard mode")
combat, tooltip.protected = true, true
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, unitData)
Check(tooltip.points[1][2] == UIParent, "Blizzard mode moved a protected tooltip in combat")
tooltip.protected = false
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, unitData)
Check(tooltip.points[1][2] == defaultContainer, "the shared Blizzard anchor was lost in combat")
BuildAtCoreAnchor()
local unreadableUnit = { blocked = true }
tooltip.primary = unreadableUnit
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, unreadableUnit)
Check(tooltip.points[1][2] == defaultContainer, "combat restriction on unit data suppressed Blizzard placement")
combat, tooltip._msufUnitTooltipOwner = false, nil
tooltip.primary = unitData
BuildAtCoreAnchor()
tooltips.Run(Enum.TooltipDataType.Unit, tooltip, unitData)
Check(tooltip.points[1][2] == UIParent, "Blizzard mode moved a unit tooltip Suite does not own")
do
    local config = m.config
    WorldFrame = Widget()
    function owner:IsProtected() return self.protected == true end
    function owner:IsAnchoringSecret() return self.secretAnchor == true end
    function owner:IsAnchoringRestricted() return self.restrictedAnchor == true end
    config.anchor, config.worldUnitAnchor, config.worldObjectAnchor = 2, 4, 2
    config.worldUnitX, config.worldUnitY, config.worldUnitDirection = 27, 19, 3
    config.unitFrameAnchor, config.unitFrameX, config.unitFrameY, config.unitFrameSide = 5, 11, 9, 2
    config.uiElementAnchor, config.uiElementX, config.uiElementY = 3, 37, 31
    m:Refresh()
    local function Place(from, data)
        Leave()
        tooltip:SetOwner(from, "ANCHOR_NONE")
        tooltip:ClearAllPoints()
        tooltip:SetPoint("TOP", UIParent, "TOP", 0, -30)
        tooltip.primary = data
        local ownerWrites = tooltip.ownerCalls
        tooltips.Run(data.type, tooltip, data)
        Check(tooltip.ownerCalls == ownerWrites, "source placement called SetOwner again")
    end
    local item = { type = Enum.TooltipDataType.Item, id = 2 }
    for _, restricted in ipairs({ false, true }) do
        combat = restricted
        Place(WorldFrame, unitData)
        Check(tooltip.points[1][1] == "TOPRIGHT" and tooltip.points[1][4] == -27, "world unit did not use its corner")
        Place(WorldFrame, item)
        Check(tooltip.points[1][1] == "TOP" and tooltip.anchor == "ANCHOR_NONE", "world object lost its Blizzard placement")
        Place(owner, unitData)
        Check(tooltip.points[1][2] == owner and tooltip.points[1][3] == "LEFT" and tooltip.points[1][4] == -11,
            "unitframe did not anchor to the configured side")
        Place(owner, item)
        Check(tooltip.anchorX == 37 and tooltip.anchorY == 31, "UI item did not use its own offsets")
    end
    -- The anchor point at the cursor: the chosen corner follows the cursor, its offsets lead away from it.
    local readCursor, follower = GetCursorPosition, nil
    for _, restricted in ipairs({ false, true }) do
        combat = restricted
        for choice, corner in pairs({ { "BOTTOMRIGHT", -37, 31 }, [3] = { "TOPRIGHT", -37, -31 }, [4] = { "TOPLEFT", 37, -31 } }) do
            config.uiElementCursorPoint = choice
            Place(owner, item)
            local placed = tooltip.points[1]
            follower = placed[2]
            Check(tooltip.anchor == "ANCHOR_NONE" and #tooltip.points == 1 and placed[1] == corner[1] and placed[4] == corner[2]
                and placed[5] == corner[3], "a UI item at the cursor ignored its anchor point " .. corner[1])
            local at = follower.points[#follower.points]
            Check(follower ~= UIParent and follower:IsShown() and at[2] == UIParent and at[4] == 100 and at[5] == 180,
                "the anchor point does not sit at the cursor")
        end
    end
    tooltip:Show()
    GetCursorPosition = function() return 240, 300 end
    follower:OnUpdate()
    local moved = follower.points[#follower.points]
    Check(moved[4] == 120 and moved[5] == 150 and tooltip.points[1][2] == follower, "the tooltip did not follow the cursor")
    local writes = #follower.points
    follower:OnUpdate()
    Check(#follower.points == writes, "a resting cursor moved the tooltip again")
    do
        -- Exercise the real visibility hooks on a custom cursor anchor in combat.
        local visibility, events = modules.tooltipVisibility, {}
        NS.Safety.Field = function(frame, key) if type(frame) == "table" then return frame[key] end end
        assert(loadfile(root .. "/MSUF_Suite/Core/TooltipScale.lua"))("MSUF_Suite", NS)
        TooltipComparisonManager = { AnchorShoppingTooltips = function() end }
        function tooltip:GetAlpha() return self.alpha end
        function tooltip:SetAlpha(alpha) self.alpha = alpha end
        ShoppingTooltip1 = { owner = tooltip, alpha = .7, GetOwner = tooltip.GetOwner, GetAlpha = tooltip.GetAlpha, SetAlpha = tooltip.SetAlpha }
        visibility.context = {
            Event = function(_, event, callback) events[event] = callback end,
            RemoveEvent = function(_, event) events[event] = nil end,
        }
        visibility.active = true
        visibility.config = { showItems = 5, showSpells = 1, showUnits = 1, revealModifier = 2, scale = 100 }
        config.uiElementCursorPoint = 3
        tooltip.alpha, tooltip.tooltipType = .8, item.type
        visibility:Enable()
        local x, reads = 240, 0
        GetCursorPosition = function() reads = reads + 1 return x, 300 end
        local function Frames(expectedReads, expectedMoves)
            local before, points = reads, #follower.points
            for i = 1, 5 do
                if i > 2 then x = x + 2 end
                if follower:IsShown() then follower:OnUpdate() end
            end
            Check(reads - before == expectedReads and #follower.points - points == expectedMoves,
                "unexpected cursor reads or writes while following a tooltip")
        end
        Place(owner, item)
        tooltip:Show()
        Check(tooltip:IsShown() and tooltip.alpha == 0 and ShoppingTooltip1.alpha == 0 and not next(events),
            "the hidden item fixture lost its comparison or started a modifier watch")
        Frames(0, 0)
        BuffFrameTooltip.primary, BuffFrameTooltip.shown = item, true
        tooltips.Run(item.type, BuffFrameTooltip, item)
        Check(follower.tip == BuffFrameTooltip, "the cursor follower did not change owners")
        Frames(5, 3)
        tooltips.Run(item.type, tooltip, item)
        Check(follower.tip == tooltip, "the hidden item lost its cursor anchor")
        Frames(0, 0)
        tooltip.scripts.OnTooltipCleared(tooltip)
        Check(tooltip.alpha == .8 and ShoppingTooltip1.alpha == .7, "clear did not reveal both frames")
        Frames(5, 4) -- catch up once, then three cursor moves

        tooltip.alpha = 0
        visibility:Refresh()
        Frames(5, 3) -- already transparent before the Suite hid it
        tooltip.scripts.OnTooltipCleared(tooltip)
        tooltip.alpha = .8
        visibility:Refresh()
        tooltip.alpha = .4
        Frames(5, 3) -- a foreign fade made it visible without a rebuild
        tooltip.scripts.OnTooltipCleared(tooltip)
        Check(tooltip.alpha == .4, "release overwrote a foreign fade")
        visibility:Refresh()
        local stop = Strict.Watch(root .. "/MSUF_Suite_Tooltips/TooltipVisibility.lua", { strict = true })
        tooltip.alpha = Strict.New("number")
        Frames(5, 3)
        tooltip.scripts.OnTooltipCleared(tooltip)
        Check(Strict.IsSecret(tooltip.alpha), "release overwrote an unreadable alpha")
        visibility:Refresh()
        Frames(5, 3)
        tooltip.scripts.OnTooltipCleared(tooltip)
        Check(Strict.IsSecret(tooltip.alpha) and #stop() == 0, "an opaque original alpha was interpreted or lost")

        tooltip.alpha, visibility.config.showItems = .8, 4
        visibility:Refresh()
        Frames(5, 3)
        tooltip.shift = true
        events.MODIFIER_STATE_CHANGED()
        Check(tooltip.alpha == .8 and ShoppingTooltip1.alpha == .7, "Shift did not reveal both frames")
        tooltip.shift = false
        events.MODIFIER_STATE_CHANGED()
        visibility.config.showItems = 5
        visibility:Refresh()
        Frames(0, 0)
        visibility.active = false
        visibility:Disable()
        Check(tooltip.alpha == .8 and ShoppingTooltip1.alpha == .7 and not next(events), "disable left concealment active")
        Frames(5, 4)
        ShoppingTooltip1, BuffFrameTooltip.shown = nil, nil
    end
    config.uiElementCursorPoint = 2
    tooltips.Run(item.type, tooltip, item)
    Check(tooltip.anchor == "ANCHOR_CURSOR_RIGHT" and tooltip.anchorX == 37 and not tooltip.points[1] and not follower:IsShown(),
        "the bottom left corner lost the client's own cursor anchor")
    config.uiElementCursorPoint = 4
    Place(owner, item)
    tooltip:Hide()
    follower:OnUpdate()
    Check(not follower:IsShown(), "the cursor was still followed after the tooltip closed")
    GetCursorPosition, config.uiElementCursorPoint = readCursor, nil
    config.uiElementAnchor = 4
    for direction, corner in ipairs({ "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT", "TOPLEFT" }) do
        config.uiElementDirection = direction
        Place(owner, item)
        local placed = tooltip.points[1]
        Check(placed[1] == corner and placed[2] == UIParent and math.abs(placed[4]) == 37 and math.abs(placed[5]) == 31,
            "a UI item ignored its anchor point " .. corner)
    end
    config.uiElementAnchor, config.uiElementDirection = 3, nil
    tooltip.primaryInfo = { getterName = "GetWorldCursor" }
    Place(UIParent, item)
    Check(tooltip.points[1][1] == "TOP" and tooltip.anchor == "ANCHOR_NONE", "native world-cursor data was mistaken for an unknown owner")
    tooltip.primaryInfo = nil
    owner.protected = true
    Place(owner, unitData)
    Check(tooltip.anchor == "ANCHOR_CURSOR_RIGHT" and tooltip.anchorX == 19, "protected owner did not fall back to the default")
    Place("secret", unitData)
    Check(tooltip.anchorX == 19 and #reported == 0, "secret owner leaked into source selection")
    combat, owner.protected = false, false
    owner.secretAnchor = true
    Place(owner, unitData)
    Check(tooltip.anchorX == 19, "a secret relative anchor bypassed the default")
    owner.secretAnchor = false
    panelPositioner(panel, owner)
    Check(panel.points[1][2] == owner, "MSUF panel lost its known originating frame")
    panelPositioner(panel)
    Check(panel.points[1][2] == UIParent, "an older host did not fall back for the custom panel")
    config.anchor = 1
    m:Refresh()
    Place(owner, unitData)
    tooltip:Show()
    owner.restrictedAnchor = true
    tooltips.Run(Enum.TooltipDataType.Unit, tooltip, unitData)
    Check(tooltip.points[1][2] == defaultContainer,
        "an open tooltip kept a stale owner anchor after the owner became restricted")
    owner.restrictedAnchor = false
    Leave()

    -- Tooltips of plain text (the micro menu: SetOwner(self, "ANCHOR_RIGHT"), SetText, Show) carry no data. A position of
    -- one source moves no other: they stay at their button unless "Buttons and windows" has a position of its own or
    -- the player lets them follow the general anchor. What Blizzard put at its default place follows that as ever.
    local AT_BUTTON, GENERAL, FIXED = "ANCHOR_RIGHT", "ANCHOR_CURSOR_RIGHT 19 23", "BOTTOMLEFT 24 24"
    local function Text(place)
        Leave()
        tooltip.primary = nil
        if place == "default" then
            GameTooltip_SetDefaultAnchor(tooltip, owner)
        else
            tooltip:SetOwner(place or owner, "ANCHOR_RIGHT")
            tooltip.points = { { "BOTTOMLEFT", place or owner, "TOPRIGHT", 0, 0 } }
        end
        tooltip:Show()
        if tooltip.anchor ~= "ANCHOR_NONE" then
            return tooltip.anchor .. (tooltip.anchorX and " " .. tooltip.anchorX .. " " .. tooltip.anchorY or "")
        end
        local at = tooltip.points[1]
        local where = at[2] == owner and "owner " or at[2] == defaultContainer and "Blizzard " or ""
        return where .. at[1] .. " " .. at[4] .. " " .. at[5]
    end
    for _, case in ipairs({
        -- general, units in the world, buttons and windows, plainAnchor: the button's tooltip, one at Blizzard's place
        { 2, 1, 1, false, AT_BUTTON, GENERAL }, { 2, 2, 1, false, AT_BUTTON, GENERAL },
        { 2, 1, 2, false, AT_BUTTON, "Blizzard BOTTOMRIGHT 0 0" }, { 2, 1, 5, false, "owner LEFT 37 31", "owner LEFT 37 31" },
        { 1, 1, 3, false, "ANCHOR_CURSOR_RIGHT 37 31", "ANCHOR_CURSOR_RIGHT 37 31" },
        { 3, 3, 1, false, AT_BUTTON, FIXED }, { 3, 1, 1, false, AT_BUTTON, FIXED },
        { 2, 1, 1, true, GENERAL, GENERAL }, { 2, 2, 1, true, GENERAL, GENERAL }, { 3, 1, 1, true, FIXED, FIXED },
        { 2, 1, 2, true, AT_BUTTON, "Blizzard BOTTOMRIGHT 0 0" }, { 1, 1, 1, true, AT_BUTTON, "Blizzard BOTTOMRIGHT 0 0" },
        { 1, 3, 1, true, AT_BUTTON, "Blizzard BOTTOMRIGHT 0 0" },
    }) do
        config.anchor, config.worldUnitAnchor, config.uiElementAnchor, config.plainAnchor = case[1], case[2], case[3], case[4]
        config.unitFrameAnchor, config.worldObjectAnchor, config.uiElementSide, config.growth = 1, 1, 1, 2
        m:Refresh()
        local label = ("general %d, world units %d, buttons %d, plain %s"):format(case[1], case[2], case[3], tostring(case[4]))
        local at, default = Text(), Text("default")
        Check(at == case[5], label .. ": the text tooltip of a button is at " .. at .. ", not " .. case[5])
        Check(default == case[6], label .. ": a text tooltip at Blizzard's place is at " .. default .. ", not " .. case[6])
        Check(Text(UIParent) == AT_BUTTON, label .. ": a text tooltip that no button owns moved")
    end
    config.plainAnchor = nil
    Leave()
end
S.editMode = false
do
    local targetName, targetsPlayer, threat = Strict.New("string"), Strict.New("boolean"), Strict.New("number")
    local paints, frameCount, scans, reads = {}, 0, 0, 0
    local publicDoubleLine = tooltip.AddDoubleLine
    function tooltip:AddDoubleLine(label, value, ...)
        assert(not Strict.IsSecret(label) and not Strict.IsSecret(value), "opaque value entered native tooltip lines")
        publicDoubleLine(self, label, value, ...)
    end
    function tooltip:NumLines() return #self.lines end
    function tooltip:GetLeftLine() return nameText end
    function tooltip:GetRightLine() return nameText end
    CreateFrame = function(kind, name, parent)
        assert(kind == "Frame" and name == nil and parent == nil, "the detail overlay must be created detached")
        frameCount = frameCount + 1
        local frame = {}
        function frame:SetParent(parent) assert(parent == tooltip); self.parent = parent end
        function frame:CreateFontString()
            assert(self.parent == tooltip, "the overlay was not attached to the tooltip")
            local font = Widget()
            paints[#paints + 1] = font
            function font:SetWordWrap() end
            function font:SetJustifyH() end
            function font:SetWidth() end
            function font:SetTextColor() end
            function font:SetAlpha(alpha) self.alpha, self.alphaSecret = alpha, nil end
            function font:SetAlphaFromBoolean(value) self.alphaSecret = value end
            function font:SetFormattedText(format, value) self.format, self.text = format, value end
            return font
        end
        return frame
    end
    local comparisonsRestricted = true
    C_Secrets.ShouldUnitComparisonBeSecret = function() return comparisonsRestricted end
    C_NamePlate = { GetNamePlates = function() scans = scans + 1 return { { unitToken = "nameplate1" } } end }
    UnitCanAttack = function(_, unit) return unit == "enemy" end
    UnitAffectingCombat = function() return true end
    UnitClassification = function() return "elite" end
    UnitDetailedThreatSituation = function() reads = reads + 1 return nil, threat, threat end
    UnitThreatSituation = function() return 3 end
    GetThreatStatusColor = function() return 1, 0, 0 end
    UnitIsUnit = function(a, b)
        if a == "enemytarget" and b == "player" then return targetsPlayer end
        return a == "nameplate1target" and b == "enemy" or a == b
    end
    UnitName = function(unit) return unit == "enemytarget" and targetName or "Elemental" end
    local settings = m.config
    m.config = { titles = true, anchor = 1, growth = 1, unitCombatStatus = true, unitClassification = true,
        target = true, selfTarget = true, unitThreatStatus = true, unitThreatPercent = true, unitTargeters = 3 }
    NS.Client.modernEquipment, NS.Client.isForever, combat = false, true, true
    local finishWatch = Strict.Watch(root .. "/MSUF_Suite_Tooltips/TooltipDetailText.lua", { strict = true })
    Build("enemy")
    Check(#finishWatch() == 0, "Lua evaluated a secret in the tooltip overlay")
    Check(#reported == 0, reported[1] or "the restricted tooltip reported an error")
    Check(LineValue("Unit status") and LineValue("Classification") == "Elite" and LineValue("Threat status") == "!",
        "Forever in combat did not show public unit details")
    Check(frameCount == 1 and #paints == 3 and rawequal(paints[1].text, targetName)
        and rawequal(paints[2].alphaSecret, targetsPlayer) and rawequal(paints[3].text, threat)
        and paints[3].format == "%.0f%%", "a secret did not reach its own display sink")
    Check(scans == 0 and not LineValue("Targeted by"), "restricted target comparisons scanned nameplates")
    Leave()
    Check(not paints[1]:IsShown() and paints[1].text == "" and paints[2].alphaSecret == nil,
        "overlays retained opaque data after the hover ended")
    comparisonsRestricted, combat = false, false
    Build("enemy")
    Check(scans == 1 and LineValue("Targeted by") == "1 - Elemental" and frameCount == 1,
        "public nameplate targeting failed or allocated a second overlay frame")
    m.config.unitThreatPercent, m.config.unitTargeters = false, 1
    Build("enemy")
    Check(reads == 2 and scans == 1, "disabled detail options still queried threat percent or nameplates")
    Leave()
    C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end,
        GetCombatConfigIDForSpecGroup = function(group) assert(group == 1); return 12 end }
    C_Traits = { GetConfigInfo = function(id) assert(id == 12); return { treeIDs = { 13 } } end,
        GetGroupDisplayInfoByTreeID = function(tree) assert(tree == 13); return {
            { groupID = 101, displayName = "Affliction" }, { groupID = 102, displayName = "Demonology" },
            { groupID = 103, displayName = "Destruction" } } end,
        GetGroupCurrencyInfo = function(_, ids) assert(#ids == 3 and ids[1] == 101); return {
            { traitNodeGroupID = 102, currencyInfos = { { spent = 11 } } },
            { traitNodeGroupID = 103, currencyInfos = { { spent = 0 } } },
            { traitNodeGroupID = 101, currencyInfos = { { spent = 40 } } } } end }
    GetZoneText, GetSubZoneText = function() return "Silithus" end, function() return "Twilight Camp" end
    local pvpFlag = Strict.New("boolean")
    UnitIsPVP = function() return pvpFlag end
    UnitFactionGroup = function() return "Alliance", "Alliance" end
    UnitClass = function() return "Paladin", "PALADIN" end
    m.config.unitIdentityIcons = true
    m.config.itemLevel, m.config.spec, m.config.unitLocation = true, true, true
    combat = true
    Build("player")
    Check(LineValue("Item level") == "610" and LineValue("Specialization") == "Affliction (40/11/0)"
        and LineValue("Zone") == "Silithus" and LineValue("Subzone") == "Twilight Camp",
        "own item level, committed Forever talents or location were lost in combat")
    Check(rawequal(paints[1].alphaSecret, pvpFlag), "a secret PvP flag did not reach the faction icon")
    Leave()
    combat = false
    -- Forever shares Retail's tooltip data (Gethe forever d3c9f5a2): its name and health bar details run too.
    m.config = { anchor = 1, growth = 1, titles = false, hideHealth = true }
    Build("party2")
    Check(nameText.text == "Elemental" and health.alpha == 0, "Forever skipped the plain name or the hidden health bar")
    Leave()
    local prevUnitName, prevConstants = UnitName, Constants
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    UnitName = function(unit)
        if unit == "party2" then return "Mira", "Stone" end
        if unit == "party3" then return "Mira Stone", "Stone" end
        return "Elemental"
    end
    local function BuildNamed(unit, line)
        tooltip.lines, tooltip.tooltipType = {}, Enum.TooltipDataType.Unit
        local row = { type = Enum.TooltipDataLineType.UnitName, unitToken = unit, lineIndex = 1, leftText = line }
        local data = { type = Enum.TooltipDataType.Unit, lines = { setmetatable({}, { __index = row, __newindex = function(_, key)
            error("tooltip line data was written: " .. tostring(key))
        end }) } }
        nameText.text = line
        tooltip.primary = data
        tooltips.Run(Enum.TooltipDataType.Unit, tooltip, data)
        tooltip:Show()
    end
    m.config = { anchor = 1, growth = 1, titles = true, hideRealm = true }
    BuildNamed("party2", "Keeper Mira Stone")
    Check(nameText.text == "Keeper Mira Stone", "Forever hideRealm stripped the player surname")
    Leave()
    m.config = { anchor = 1, growth = 1, titles = false, hideRealm = false }
    BuildNamed("party2", "Keeper Mira Stone")
    Check(nameText.text == "Mira Stone", "Forever plain name hyphenated or dropped the surname")
    Leave()
    m.config = { anchor = 1, growth = 1, titles = false, hideRealm = true }
    BuildNamed("party2", "Keeper Mira Stone")
    Check(nameText.text == "Mira Stone", "Forever plain name with hideRealm dropped the surname")
    Leave()
    m.config = { anchor = 1, growth = 1, titles = false, hideRealm = false }
    BuildNamed("party3", "Keeper Mira Stone")
    Check(nameText.text == "Mira Stone", "Forever plain name duplicated an already merged surname")
    Leave()
    Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR = "/"
    BuildNamed("party2", "Keeper Mira/Stone")
    Check(nameText.text == "Mira/Stone", "Forever plain name ignored the client surname separator")
    Leave()
    UnitName, Constants = prevUnitName, prevConstants
    m.config = settings
    NS.Client.modernEquipment, NS.Client.isForever = true, false
end
-- Retail 12.2 keeps the native unit content on a separate Core-owned tooltip.
do
    local owned = setmetatable({ shown = false, lines = {}, scripts = {}, points = {} }, { __index = tooltip })
    local labels = { Widget(), Widget() }
    function owned:GetLeftLine(index) return labels[index] end
    local origin = Widget()
    function origin:IsAnchoringSecret() return false end
    function origin:IsAnchoringRestricted() return false end
    bridge.UnitFrameNativeTooltip = function() return owned end
    bridge.UnitFrameTooltipOwner = function(frame) if frame == owned then return origin end end
    m.config.titles, m.config.hideGuild, m.config.guildRank = false, true, true
    m.config.anchor, m.config.unitFrameAnchor, m.config.unitFrameSide = 1, 5, 2
    m.config.unitFrameX, m.config.unitFrameY = 11, 9
    m:Refresh()
    local previousName = nameText.text
    local previousSharedLineCount = #tooltip.lines
    local data = Data("player")
    data.lines[2] = { lineIndex = 2, leftText = "<guild>" }
    owned.primary = data
    owned:SetOwner(UIParent, "ANCHOR_CURSOR")
    tooltips.Run(Enum.TooltipDataType.Unit, owned, data)
    owned:Show()
    Check(labels[1].text ~= nil and labels[2].text == "" and #owned.lines > 0 and nameText.text == previousName
        and #tooltip.lines == previousSharedLineCount, "owned unit details painted the global tooltip or did not run")
    Check(owned.points[1][2] == origin and owned.points[1][3] == "LEFT", "owned tooltip lost the source anchor")
    local open, current = S.TooltipLines.Open(owned)
    Check(open == owned and current == data, "open unit tooltip inspection still points at GameTooltip")
    local count, nativePoints = #owned.lines, owned.points
    tooltips.Run(Enum.TooltipDataType.Item, owned, { type = Enum.TooltipDataType.Item, id = 4 })
    Check(#owned.lines == count and owned.points == nativePoints, "the native unit frame was accepted for item details")
    local unrelated = setmetatable({ lines = {} }, { __index = tooltip })
    tooltips.Run(Enum.TooltipDataType.Unit, unrelated, data)
    Check(#unrelated.lines == 0, "arbitrary tooltip gained Suite unit details")
    owned.contextAllowed = false
    tooltips.Run(Enum.TooltipDataType.Unit, owned, data)
    Check(not S.TooltipLines.Open(owned) and #owned.lines == count, "context-denied tooltip handled details")
    owned.contextAllowed = true
    owned:Hide()

    m.config.itemLevel, m.config.inspectHovered = true, true
    m:Refresh()
    now = now + 30
    owned.primary, owned.lines, owned.tooltipType = Data("ownedParty"), {}, Enum.TooltipDataType.Unit
    local requests, sharedShows = inspectRequests, tooltip.shows
    tooltips.Run(Enum.TooltipDataType.Unit, owned, owned.primary)
    owned:Show()
    Check(inspectRequests == requests + 1 and m.pendingInspect.guid == "GUID-ownedParty",
        "the hover inspect missed the owned tooltip")
    m.events.INSPECT_READY(m, "INSPECT_READY", "GUID-ownedParty")
    local found
    for _, line in ipairs(owned.lines) do if line[1] == "Item level" then found = line[2] end end
    Check(found == tostring(inspectLevel) and tooltip.shows == sharedShows, "inspect result reached the wrong tooltip")
    owned:Hide()
end
-- MSUF's own unit panel (unit frame provider "MSUF") gets the same details:
-- the shared lines hand Tooltip details a plain frame view of the panel.
do
    local function Text()
        local text = { color = { 1, 1, 1, 1 }, points = {} }
        function text:SetText(value) self.text = value end
        function text:GetText() return self.text end
        function text:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
        function text:GetTextColor() return unpack(self.color) end
        function text:GetFont() return "font", 10, "" end
        function text:SetPoint(...) self.points[#self.points + 1] = { ... } end
        function text:Show() self.shown = true end
        function text:Hide() self.shown = false end
        function text:GetStringWidth() return 50 end
        text.SetWordWrap, text.SetJustifyH, text.SetWidth = function() end, function() end, function() end
        return text
    end
    local function PlainFrame()
        local frame = { shown = true, scripts = {}, texts = {} }
        -- A plain frame has no tooltip scripts; the client refuses to hook one.
        function frame:HasScript(name) return name == "OnShow" or name == "OnHide" end
        function frame:HookScript(name, callback)
            assert(self:HasScript(name), "Frame doesn't have a " .. name .. " script")
            local old = self.scripts[name]
            self.scripts[name] = function(...) if old then old(...) end callback(...) end
        end
        function frame:CreateFontString()
            local text = Text()
            self.texts[#self.texts + 1] = text
            return text
        end
        function frame:Show() self.shown = true end
        function frame:IsShown() return self.shown end
        function frame:Hide()
            local was = self.shown
            self.shown = false
            if was and self.scripts.OnHide then self.scripts.OnHide(self) end
        end
        function frame:SetHeight(value) self.height = value end
        function frame:GetHeight() return self.height end
        function frame:GetWidth() return 260 end
        frame.SetAllPoints = function() end
        return frame
    end
    local panel = PlainFrame()
    panel.height = 90
    for _, key in ipairs({ "name", "line2", "line3", "line4", "line5" }) do panel[key] = Text() end
    panel.name:SetText("Plain name <AFK>")
    local view
    CreateFrame = function() view = PlainFrame() return view end
    local settings = m.config
    m.config = { guildRank = true, target = true, selfTarget = true, anchor = 1, growth = 1, titles = true }
    local errors = #reported
    Check(panelObservers.lines, "the shared tooltip lines do not watch the MSUF unit panel")
    panelObservers.lines(panel, "party1")
    local rows = {}
    for i = 1, #view.texts, 2 do
        if view.texts[i].shown then rows[view.texts[i].text] = view.texts[i + 1].text end
    end
    Check(#reported == errors, "Tooltip details raised on the MSUF unit panel: " .. tostring(reported[#reported]))
    Check(rows["Guild rank"] == "Officer" and rows.Target ~= nil and panel.height == 90 + 2 * 12,
        "Tooltip details did not reach the MSUF unit panel")
    panel:Hide()
    Check(panel.height == 90 and not view.texts[1].shown, "the hidden MSUF unit panel kept its details")
    -- Without titles Tooltip details writes the plain name; the host's line already is one.
    m.config.titles = false
    panel:Show()
    panelObservers.lines(panel, "party2")
    Check(panel.name.text == "Plain name <AFK>", "Tooltip details overwrote the MSUF panel's name line")
    m.config = settings
end
m.active = false
m:Disable()
Check(panelPositioner == nil, "disabling tooltip details kept control of the Core panel anchor")
Build("party1")
Check(#tooltip.lines == 0 and health.alpha == 1 and #reported == 0, "the disabled module kept adding lines")
print("Tooltip details: " .. checks .. " checks passed")
