local root = assert(arg[1])
ChatFrameUtil = {} -- Forever 1.60.1 loads the base table without the masking helpers.
local F = assert(loadfile(root .. "/tools/tests/comfort_fixture.lua"))()
local E = F.New(root, false)
local S, NS = E.S, E.NS
date = os.date
local chat = { M = { config = { historyLines = 20 } } }
E.P.Chat = chat
E:Load("MSUF_Suite_Chat/Copy.lua")
E:Load("MSUF_Suite_Chat/History.lua")
-- The browser keeps its snapshot only while its window is open (up to 16 tabs of 1000 lines otherwise stay in memory), and
-- turning Chat off closes it. The stand-in window hides first when it is already shown, as the shared window does.
local shown, held = nil, setmetatable({}, { __mode = "v" })
local parent = S.CreateFrame("Frame")
S.ToolListWindow = {
    Open = function(owner, spec)
        if shown and shown.spec.onHide then shown.spec.onHide(shown.owner) end
        shown = S.CreateFrame("Frame", nil, parent)
        shown.owner, shown.spec = owner, spec
        held.rows = spec.rows(owner)
        return {}
    end,
    Refresh = function(owner) if shown and shown.owner == owner then held.rows = shown.spec.rows(owner) end end,
    Close = function(owner)
        if not (shown and shown.owner == owner) then return end
        local window = shown
        shown = nil
        window.spec.onHide(owner)
    end,
}
E:Load("MSUF_Suite_Chat/HistoryBrowser.lua")

local ring = chat.HistoryRing("1:General")
for i = 1, 25 do chat.HistoryStore(ring, "|cffffffffMessage " .. i .. "|r", 1, 1, 1) end
local rows = chat.HistorySnapshot()
assert(#rows == 20 and rows[1].text == "Message 25" and rows[20].text == "Message 6", "search snapshot is newest first and bounded")
chat.HistoryStore(ring, "|Hitem:1|h[Item]|h", 1, 1, 1)
rows = chat.HistorySnapshot()
assert(rows[1].text == "[Item]" and rows[1].search:find("General", 1, true), "plain searchable text keeps tab identity")
chat.HistoryStore(ring, "|HBNplayer:|Ksecret|k|h[Person]|h", 1, 1, 1)
assert(not chat.HistorySnapshot()[1].text:find("|K", 1, true), "cross-session names sanitized")
chat.M:ClearHistory(); assert(#chat.HistorySnapshot() == 0, "cleared history disappears")
chat.M.config = nil
S.Config = function() return { historyLines = 20 } end
chat.HistoryStore(chat.HistoryRing("2:Disabled"), "Saved while previously enabled", 1, 1, 1)
assert(#chat.HistorySnapshot() == 1, "saved archive opens when chat module was never enabled this session")

chat.M:OpenHistory()
assert(#held.rows == 1, "the browser lists the saved message")
chat.M:OpenHistory()
assert(#held.rows == 1, "opening the browser again lost its rows")
chat.HistoryStore(chat.HistoryRing("3:Trade"), "Another saved message", 1, 1, 1)
local refreshAction
for _, action in ipairs(shown.spec.actions) do
    if action.label == "Refresh saved messages" then refreshAction = action end
end
assert(refreshAction).run(shown.owner, nil, shown)
assert(#held.rows == 2, "Refresh saved messages did not take a new snapshot")
S.ToolListWindow.Close(shown.owner)
collectgarbage()
assert(held.rows == nil, "the snapshot outlived its window")
chat.M:OpenHistory()
assert(#held.rows == 2, "the browser did not open again after its snapshot was released")
assert(chat.HistoryDisable, "Chat has no way to close the history browser")
chat.HistoryDisable()
assert(shown == nil, "turning Chat off left the history browser open")
collectgarbage()
assert(held.rows == nil, "turning Chat off kept the snapshot")

local reads, filled = 0, true
local bar1 = { index = 1, key = { Visibility = "bar1Visibility" } }
local action = { M = { active = true, config = {} }, ENUM = { VISIBILITY = { NEVER = 6 } }, BUTTONS = 12, owned = {
    { command = "ACTIONBUTTON1", bar = bar1, index = 1, button = { GetAttribute = function() return 1 end } },
    { command = "ACTIONBUTTON2", bar = bar1, index = 2, button = { GetAttribute = function() return E.secret end } },
} }
E.P.ActionBars = action
NS.ActionBarTitles = { "Action bar 1" }
GetActionInfo = function(slot)
    reads = reads + 1
    assert(slot == 1)
    if filled then return "spell", 7 end
end
local binding
-- The local host includes hidden Suite bindings. Only the action slot has a key.
NS.HostBridge = { KeyBindingGroups = function()
    return { { commands = { "MSUFSUITE_QUICK_ACTIONS" } } }
end }
GetBindingKey = function(command)
    if command == "ACTIONBUTTON1" then return binding end
end
C_Spell = { GetSpellInfo = function() return { name = "Heal" } end }
NS.ActionBarVisibilityMode = function(config, index) return config["bar" .. index .. "Visibility"] end
E:Load("MSUF_Suite_ActionBars/KeyAudit.lua")
rows = S.ActionKeyAuditRows(true)
assert(#rows == 1 and reads == 1 and rows[1].label:find("Heal"), "only public actual action slots inspected")
E:Combat(true); assert(#S.ActionKeyAuditRows(false) == 0 and reads == 1, "no action scan in combat")
E:Combat(false)
binding = "1"
assert(#S.ActionKeyAuditRows(true) == 0, "bound action disappears from issues-only list")
assert(#S.ActionKeyAuditRows(false) == 1, "full review retains bound action")

E:Load("MSUF_Suite_QualityOfLife/KeyAudit.lua")
GetNumBindings = function() return 0 end
S.ToolListWindow.ValidateVisible = function(owner) return shown and shown.owner == owner and shown:IsVisible() end
local review = E:Start("keyAudit", { enabled = true, onlyIssues = false })
review:Open()
assert(#held.rows == 1, "a new review uses the saved filter")
local function refresh() shown.spec.actions[1].run(review) end
S.Set("keyAudit", "onlyIssues", true)
assert(#held.rows == 0, "the open review still shows the bound action")
refresh()
assert(#held.rows == 0, "a new scan lost the saved filter")
S.Set("keyAudit", "onlyIssues", false)
assert(#held.rows == 1, "an empty review ignored the saved filter change")
for _, saved in ipairs({ true, false }) do
    parent:Hide()
    local before = reads
    assert(shown:IsShown() and not shown:IsVisible())
    assert(S.Set("keyAudit", "onlyIssues", saved) and review.config.onlyIssues == saved)
    assert(reads == before, "the hidden review scanned actions")
    parent:Show()
    refresh()
    local refreshed = #held.rows
    assert(reads == before + 1, "manual refresh must scan once")
    review:Open()
    assert(#held.rows == (saved and 0 or 1) and refreshed == #held.rows, "refresh after parent hide differs from reopen")
end
shown.spec.actions[2].run(review)
local before = reads
parent:Hide()
review:Refresh()
parent:Show()
review:Refresh()
assert(reads == before, "an unchanged empty review rescanned actions")
refresh()
assert(#held.rows == 0 and not review.config.onlyIssues, "a refresh lost or persisted the temporary filter")
before = reads
parent:Hide()
S.Set("keyAudit", "onlyIssues", true)
parent:Show()
shown.spec.actions[2].run(review)
assert(reads == before + 1 and #held.rows == 1, "toggle after parent hide must switch the displayed view once")
refresh()
assert(#held.rows == 1 and review.config.onlyIssues, "the older hidden change overrode the latest temporary choice")
filled = false
before = reads
assert(S.Set("keyAudit", "onlyIssues", false))
assert(reads == before + 1 and #held.rows == 0, "saving all entries retained a removed action")
refresh()
assert(reads == before + 2 and #held.rows == 0, "manual refresh disagrees with saving all entries")
filled, binding = true, nil
shown.spec.actions[2].run(review)
assert(#held.rows == 1 and held.rows[1].unbound and not review.config.onlyIssues, "temporary issues must show the unbound slot")
binding = "1"
before = reads
assert(S.Set("keyAudit", "onlyIssues", true))
assert(reads == before + 1 and #held.rows == 0, "saving issues only retained a newly bound action")

for _, saved in ipairs({ true, false }) do
    local function changeTwice()
        assert(S.Set("keyAudit", "onlyIssues", not saved))
        assert(S.Set("keyAudit", "onlyIssues", saved))
    end
    S.Set("keyAudit", "onlyIssues", saved)
    review:Open()
    shown.spec.actions[2].run(review)
    local temporary = saved and 1 or 0
    parent:Hide()
    before = reads
    review:Refresh()
    parent:Show()
    refresh()
    assert(reads == before + 1 and #held.rows == temporary, "unchanged hidden refresh lost the temporary view")
    changeTwice()
    local visible = #held.rows
    assert(visible == (saved and 0 or 1), "visible changes did not restore the saved view")
    shown.spec.actions[2].run(review)
    parent:Hide()
    before = reads
    changeTwice()
    parent:Show()
    assert(reads == before and #held.rows == temporary, "hidden changes updated the snapshot")
    refresh()
    assert(reads == before + 1 and #held.rows == visible, "two hidden changes did not restore the saved view")
    parent:Hide()
    changeTwice()
    parent:Show()
    shown.spec.actions[2].run(review)
    refresh()
    assert(reads == before + 3 and #held.rows == temporary and review.config.onlyIssues == saved,
        "two hidden changes overrode a newer temporary choice")
    parent:Hide()
    before = reads
    changeTwice()
    parent:Show()
    review:Refresh()
    assert(reads == before + 1 and #held.rows == visible, "automatic refresh missed the pending filter change")
end

NS.CDM = { SLOTS = { { key = "ess", title = "Essential" } }, KEYS = { ess = { on = "on", vis = "vis",
    alpha = "alpha", oocAlpha = "ooc", hideMounted = "mounted", hideVehicle = "vehicle", hideReady = "ready" } },
    VIS = { HIDDEN = 4, COMBAT = 2, COMBAT_OR_TARGET = 3 } }
local config = { enabled = true, on = true, vis = 1, alpha = 100, ooc = 100 }
S.Config = function() return config end
S.Availability = function() return true end
S.states = { cooldownManager = {} }
assert(loadfile(root .. "/MSUF_Suite/Core/CDMInspection.lua"))("test", NS)
rows = S.CDMInspectionRows(); assert(#rows == 1 and rows[1].reason:find("Blizzard"), "config inspection does not promise spell visibility")
config.on, config.vis, config.ooc, config.mounted = false, 4, 0, true
rows = S.CDMInspectionRows()
assert(rows[1].reason:find("switched off", 1, true) and rows[1].reason:find("Hidden", 1, true)
    and rows[1].reason:find("opacity", 1, true), "all applicable configured causes explained")
E:Load("MSUF_Suite_Modules/PreparationStatus.lua")
assert(S.PlanningReadiness()[1].status == "unknown", "disabled reminder is not ready")
S.instances.buffReminders = { active = true, list = { entries = { { present = true }, { present = false } } }, listen = {}, environment = {} }
assert(S.PlanningReadiness()[1].status == "missing", "existing missing result reused")
S.instances.buffReminders.list.needsFullRefresh = true
assert(S.PlanningReadiness()[1].status == "unknown", "stale owner cache is not ready")
print("PASS everyday archives: saved chat search, key review, visibility causes and cached preparation")
