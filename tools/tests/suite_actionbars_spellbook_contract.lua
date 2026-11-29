local root = assert(arg[1], "Suite root")
local source = arg[2] or root .. "/MSUF_Suite_ActionBars/Visibility.lua"
local runtimeRoot = arg[3] or root
local nativeSource = arg[4] or runtimeRoot .. "/MSUF_Suite_ActionBars/NativeButtons.lua"
local pageEvent = "PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged"
local missing = "Missing from action bars"
local disabled = "On a disabled action bar"
local secret = setmetatable({}, {
    __index = function() error("secret value was indexed") end,
    __eq = function() error("secret value was compared") end,
})
local function Public(value) return not rawequal(value, secret) end

local activeMode, never = 1, 6
local config = {showOnPanels = false, castHighlight = true, procGlow = 1}
local function Noop() end
local actionBars = {
    M = {active = true, config = config},
    records = {},
    directDuration = true,
    style = {},
    Painter = {api = {}, AcquireRange = Noop, SetGlow = Noop},
    ENUM = {
        PROC_GLOW = {BLIZZARD = 1, PIXEL = 2},
        BAR = {MAIN = 1, INDEPENDENT = 10},
        VISIBILITY = {ALWAYS = activeMode, COMBAT = 2, OUT_OF_COMBAT = 3, MOUSEOVER = 4, MOUSEOVER_OR_COMBAT = 5, NEVER = never},
        TOOLTIP = {},
    },
    bars = {
        [2] = {buttons = {{currentSlot = 61}, {currentSlot = 62}}, count = 1},
        [9] = {buttons = {{currentSlot = 37, base = 13}}, count = 1},
        [10] = {buttons = {{}}, count = 1},
    },
    panelsOpen = false,
    Frame = function() end,
    SyncQuickKeybind = function() end,
    Count = function(bar) return bar.count end,
}
local combat, gamepad = false, false
local private = {ActionBars = actionBars}
local suite = {Suite = {}}

local nativeButton = {
    SpellHighlightTexture = {Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end},
    SpellHighlightAnim = {Play = function(self) self.playing = true end, Stop = function(self) self.playing = false end},
}
nativeButton.SpellHighlightAnim.GetParent = function() return nativeButton end
local proc = {shown = true}
nativeButton.SpellActivationAlert = proc
local bar = {native = true}
local record = {native = true, button = nativeButton, bar = bar}
bar.buttons = {record}
actionBars.records[nativeButton] = record

local owner, shown, lines = nil, false, {}
local refreshes, highlights, callback = 0, 0, nil
local slots = {[21562] = {61}}
local env = setmetatable({
    MSUF_NS = {Client = {Flavor = "Mainline", IsForever = true}},
    MSUFSuite = suite,
    issecretvalue = function(value) return not Public(value) end,
    canaccesstable = Public,
    ActionButtonSpellAlertManager = {},
    SpellBookItemMixin = {HasValidData = function() return true end},
    SharedActionButton_RefreshSpellHighlight = function(button, active)
        if active then
            button.SpellHighlightTexture:Show()
            button.SpellHighlightAnim:Play()
        else
            button.SpellHighlightTexture:Hide()
            button.SpellHighlightAnim:Stop()
        end
    end,
    InCombatLockdown = function() return combat end,
    UnitAffectingCombat = function() return combat end,
    InputUtil = {IsGamepadUIEnabled = function() return gamepad end},
    Enum = {SpellBookItemType = {Spell = 1, PetAction = 2}},
    C_ActionBar = {FindSpellActionButtons = function(id)
        assert(suite.Finite(id), "spellbook queried an unreadable action ID")
        return slots[id]
    end},
    SpellSearchUtil = {GetTooltipForActionBarStatus = function(status)
        if status == 2 then return missing end
        if status == 4 then return disabled end
    end},
    EventRegistry = {RegisterCallback = function(_, event, fn, callbackOwner)
        assert(event == pageEvent and not callback, "duplicate or unexpected callback")
        callback = function() fn(callbackOwner) end
    end},
    GameTooltip = {
        GetOwner = function() return owner end,
        IsShown = function() return shown end,
        NumLines = function() return #lines end,
        GetLeftLine = function(_, index)
            return {
                GetText = function() return lines[index] end,
                SetText = function(_, text) lines[index] = text end,
            }
        end,
        Show = function() refreshes = refreshes + 1 end,
    },
    hooksecurefunc = function(target, method, after)
        if method ~= "OnIconEnter" and method ~= "Play" then return end
        assert(not target.hooked, "the hover hook was installed twice")
        local original = assert(target[method])
        target.hooked = true
        target[method] = function(self) original(self); after(self) end
    end,
}, {__index = _G})
env._G = env

local function Load(path, addon, namespace)
    setfenv(assert(loadfile(path)), env)(addon, namespace)
end

-- Load the real namespace wiring so test helpers do not mask a missing runtime export.
Load(runtimeRoot .. "/MSUF_Suite/Core/Platform.lua", "MSUF_Suite", suite)
Load(runtimeRoot .. "/MSUF_Suite_Modules/Runtime.lua", "MSUF_Suite_Modules", {})
Load(runtimeRoot .. "/MSUF_Suite_ActionBars/Bootstrap.lua", "MSUF_Suite_ActionBars", private)
suite.ActionBarVisibilityMode = function(_, index) return config[index] or activeMode end
suite.Suite.USABLE = {OUT_OF_RANGE = 4}
suite.Suite.ActionBarPreviewSlot = function(bar, index) return actionBars.bars[bar].buttons[index].currentSlot end

local function Row(id, status)
    local row = {
        Button = {}, spellBookItemInfo = {itemType = 1, actionID = id, spellID = id}, actionBarStatus = status,
        HasValidData = env.SpellBookItemMixin.HasValidData,
        OnIconEnter = function(self)
            owner, shown = self.Button, true
            lines = {"Prayer of Fortitude", "Rank 1", env.SpellSearchUtil.GetTooltipForActionBarStatus(status), "Another line"}
            highlights = highlights + 1
            env.SharedActionButton_RefreshSpellHighlight(nativeButton, true)
        end,
    }
    row.Button.GetParent = function() return row end
    return row
end

local row = Row(21562, 4)
local frames = {row, {}}
env.PlayerSpellsFrame = {
    SpellBookFrame = {
        PagedSpellsFrame = {GetFrames = function() return frames end},
        HookScript = function() end,
        IsVisible = function() return true end,
    },
}
Load(source, "MSUF_Suite_ActionBars", private)
Load(nativeSource, "MSUF_Suite_ActionBars", private)
actionBars.RefreshNativeBar(bar)
actionBars.RefreshNativeBar(bar)
actionBars.SyncPanelReveal()
row:OnIconEnter()
assert(lines[3] == "", "the spellbook still reports a disabled Blizzard bar for a spell on an enabled Suite bar")
assert(lines[2] == "Rank 1" and lines[4] == "Another line" and highlights == 1 and refreshes == 1,
    "the correction changed other tooltip text or the native hover path")
assert(not nativeButton.SpellHighlightTexture.shown and not nativeButton.SpellHighlightAnim.playing,
    "the native action button still pulses while hovering a spellbook entry")
env.SharedActionButton_RefreshSpellHighlight(nativeButton, true)
assert(not nativeButton.SpellHighlightTexture.shown and not nativeButton.SpellHighlightAnim.playing and proc.shown,
    "a native repaint restarted the spellbook pulse or touched a proc glow")

owner = {GetParent = function() return {} end}
env.SharedActionButton_RefreshSpellHighlight(nativeButton, true)
assert(nativeButton.SpellHighlightTexture.shown and nativeButton.SpellHighlightAnim.playing,
    "a highlight outside the spellbook was suppressed")
env.SharedActionButton_RefreshSpellHighlight(nativeButton, false)
config[2] = never
row:OnIconEnter()
assert(lines[3] == disabled, "a switched-off Suite bar counted as enabled")
config[2] = activeMode
slots[21562] = {62}
row:OnIconEnter()
assert(lines[3] == disabled, "a slot beyond the enabled button count counted as available")
slots[21562] = {13}
row:OnIconEnter()
assert(lines[3] == disabled, "an inactive page counted as the current slot")
slots[21562] = {37}
row:OnIconEnter()
assert(lines[3] == "", "a currently paged Suite button was missed")

slots[21562] = {400}
row:OnIconEnter()
assert(lines[3] == disabled, "a slot without a Suite button counted as placed")
slots[21562] = {37}

local nextRow = Row(21562, 2)
frames = {nextRow}
nextRow:OnIconEnter()
assert(lines[3] == missing)
callback()
assert(lines[3] == "", "the already-open tooltip after repagination was not corrected")
callback()
nextRow.spellBookItemInfo.actionID, nextRow.spellBookItemInfo.spellID = 21564, 21564
nextRow:OnIconEnter()
assert(lines[3] == missing, "another rank counted as the displayed rank")
nextRow.spellBookItemInfo.actionID = secret
nextRow:OnIconEnter()
assert(lines[3] == missing, "an unreadable spell ID was used")

local independent = actionBars.bars[10].buttons[1]
independent.virtualAction = {kind = "spell", id = 21564}
nextRow.spellBookItemInfo.actionID = 21564
slots[21564] = secret
nextRow:OnIconEnter()
assert(lines[3] == "", "a directly assigned spell on Suite bar 10 was missed")
independent.virtualAction = nil
nextRow:OnIconEnter()
assert(lines[3] == missing, "the removed spell was still counted or unreadable slots were used")

combat = true
row:OnIconEnter()
assert(lines[3] == disabled, "the combat tooltip was modified")
combat, gamepad = false, true
row:OnIconEnter()
assert(lines[3] == disabled, "the gamepad action bar status was modified")
private.NS.Client.isForever, env.InputUtil = false, nil
row:OnIconEnter()
assert(lines[3] == "", "Retail needed a Forever-only input query")
gamepad, actionBars.M.active = false, false
row:OnIconEnter()
assert(lines[3] == disabled, "the disabled module changed the tooltip")

print("Spellbook action-bar status: native and paged slots, exact ranks, independent spell, warnings and guards")
