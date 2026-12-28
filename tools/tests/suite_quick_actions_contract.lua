local root = assert(arg[1], "repository root required")
local Fixture = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")
function wipe(value) for key in pairs(value) do value[key] = nil end end
local function Check(expected, actual, description)
    assert(expected == actual, description .. " (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")")
end

local function VerifyTransferPage()
    local options = root .. "/MSUF_Suite_Options/Pages/"
    local registered, sections, loads = {}, {}, 0
    local P = { Suite = {}, HM = {}, Tr = function(value) return value end,
        LoadEditors = function() loads = loads + 1 return true end,
        M = { RegisterPage = function(key, page) registered[key] = page end },
        W = { PageBuilder = function() return {} end },
        LazySection = function(_, id, title, open, parts) sections[id] = { title = title, open = open, build = parts.content } end }
    assert(loadfile(options .. "ActionBars/ActionBarsSnapshots.lua"))("MSUF_Suite_Options", P)
    local transfer = assert(registered.suite_actionbar_setups, "the quick action's transfer page is unregistered")
    Check(0, loads, "declaring the transfer page keeps editor content cold")
    transfer.build({})
    Check(1, loads, "opening the transfer page requests editor content")
    local section = assert(sections.suite_actionbars_account_transfer, "the page does not offer the transfer controls")
    Check("Account transfer", section.title, "existing transfer section")
    Check(true, section.open, "the tool opens with the transfer section expanded")

    -- Exercise the page's real input, preview, assignment and confirmation callbacks.
    local S = Fixture.New(root, false).S
    local function Ignore() end
    local input, buttons, accept, queued = S.CreateFrame("EditBox"), {}
    input.SetMaxLetters = Ignore
    P.HM.SkipHistoryCheckpoint, P.HM.GetSectionWidth = Ignore, Ignore
    P.M.BindTextInputAt = function() return input end
    local selectView, queuedTarget
    P.M.TrackRefresh, P.Refresh = Ignore, Ignore
    P.M.BindDropdownAt = function(_, _, _, _, _, _, _, _, set, key)
        if key == "transfer.list" then selectView = set end
    end
    P.SetButtonText, P.SetTranslatedText = input.SetText, input.SetText
    P.Meta = function(_, _, key) return key end
    P.Combat = function() return false end
    P.Text = function(body, label)
        local text = S.QoLLabel(body, label)
        text.SetMaxLines = Ignore
        return text
    end
    P.Button = function(_, _, _, _, _, _, run, _, key)
        local button = S.CreateFrame("Button")
        buttons[key], button.run = button, run
        return button
    end
    local destination = "Target"
    P.AskText = function(_, _, submit) submit(destination) end
    P.Confirm = function(_, _, callback) accept = callback end
    P.Suite.ActionBarSnapshots = {
        Status = function() return { saved = {}, pending = {} } end,
        Decode = function(value) return { records = { { name = value, slots = {}, keys = {} } } } end,
        Queue = function(packet, assignments)
            queued, queuedTarget = packet.records[1].name, assignments[1]
            return true
        end,
        Export = function() return "Exported" end,
    }
    section.build(S.CreateFrame("Frame"))
    local function Paste(text) input:SetText(text) input.scripts.OnTextChanged(input, true) end
    local preview, assign, queue = buttons["transfer.preview"], buttons["transfer.row1"], buttons["transfer.queue"]
    Paste("A")
    preview.run()
    assign.run()
    Check(true, queue.enabled, "assigning a previewed transfer enables queue")
    preview.run()
    Check(true, queue.enabled, "previewing the same package lost its assignments")
    queue.run()
    Paste("B")
    Check(false, queue.enabled, "pasting a new package leaves the old transfer armed")
    accept()
    Check(nil, queued, "old confirmation queued the wrong package")
    preview.run()
    assign.run()
    buttons["transfer.export"].run()
    Check(false, queue.enabled, "export leaves the old transfer armed")
    preview.run()
    assign.run()
    local enqueue, errorText = P.Suite.ActionBarSnapshots.Queue
    P.M.ShowStatusFeedback = function(text) errorText = text end
    for reason, clue in pairs({ pending = "already queued", class = "class", limit = "full", busy = "in progress",
        unavailable = "unavailable", duplicate = "duplicate", target = "realm and optional loadout", invalid = "could not be read" }) do
        if reason == "target" then
            assign.run()
            destination = "Target|"
            assign.run()
        end
        P.Suite.ActionBarSnapshots.Queue = function() return nil, reason end
        errorText = nil
        queue.run()
        accept()
        assert(errorText and errorText:find(clue, 1, true), reason .. " reported as " .. tostring(errorText))
        Check(true, queue.enabled, "queue failure dropped the assignment")
    end
    assign.run()
    destination = "Target | Raid"
    assign.run()
    selectView("saved")
    Check(false, assign:IsShown(), "saved list retained an import row")
    preview.run()
    Check(true, assign:IsShown(), "preview did not reopen the import list")
    P.Suite.ActionBarSnapshots.Queue = enqueue
    queue.run()
    accept()
    Check("Exported", queued, "a fresh preview cannot be queued")
    Check(destination, queuedTarget, "reopening the preview changed its assigned character or loadout")

    local handle = assert(io.open(options .. "ActionBars/ActionBars.lua", "rb"))
    local actionBars = handle:read("*a")
    handle:close()
    assert(not actionBars:find("P.ActionBarSnapshotsPage", 1, true), "the Action Bars page still mounts the transfer tool")
end
VerifyTransferPage()

local function NewWorld(forever)
    local E = Fixture.New(root, forever)
    local NS, S = E.NS, E.S
    local calls = { loads = 0, panels = 0 }
    MSUFSuite, SlashCmdList = NS, {}
    NS.Text = S.Text
    NS.PublicText = S.PublicText
    S.started = true
    local create = S.QoLWindow
    S.QoLWindow = function(...)
        local frame = create(...)
        frame.EnableGamePadButton = function(self, enabled) self.padEnabled = enabled end
        return frame
    end
    S.GamepadUI = function() return E.gamepad == true end
    S.Dispatch = function(fn, ...) return fn(...) end
    NS.Finish = function(fn, ...) return fn(...) end
    Enum.GameRule = { CharacterPanelDisabled = 1, WorldMapDisabled = 2 }
    C_GameRules = { IsGameRuleActive = function() return E.disabled or false end }
    CharacterFrame = S.CreateFrame("Frame")
    WorldMapFrame = S.CreateFrame("Frame")
    CharacterFrame:Hide()
    WorldMapFrame:Hide()
    ShowUIPanel = function(panel)
        assert(not E.combat and not E.gamepad)
        calls.panels = calls.panels + 1
        panel:Show()
    end
    HideUIPanel = function() error("Quick Actions must open, never toggle, a native window") end

    E:Load("MSUF_Suite/Core/CharacterData.lua", true)
    S.CharacterData = NS.CharacterData
    local build = setmetatable({}, { __index = function() return function() return {} end end })
    NS.CatalogBuild = { ForAddon = function() return build end }
    E:Load("MSUF_Suite/Core/CharacterTabs.lua", true)
    E:Load("MSUF_Suite/Core/CharacterBindings.lua", true)
    E:Load("MSUF_Suite/Core/Catalog/CharacterPanel.lua", true)
    S.CharacterHeader = NS.CharacterHeader
    local characterConfig = { showEquipmentTab = true }
    S.Config = function(id) Check("characterPanel", id, "character route config") return characterConfig end
    C_AddOns = { LoadAddOn = function(addon)
        Check("MSUF_Suite_Modules", addon, "lazy runtime")
        calls.loads = calls.loads + 1
        E:Load("MSUF_Suite_Modules/MicroMenu.lua")
        E:Load("MSUF_Suite_Modules/QuickActions.lua")
        return true
    end }
    E:Load("MSUF_Suite/Core/QuickActionsCommand.lua", true)
    Check("/msufactions", SLASH_MSUFSUITEQUICKACTIONS1, "slash registered")
    Check(0, calls.loads, "no runtime loaded by the command file")
    return E, calls
end

local function FindWindow(E, owner)
    for _, frame in ipairs(E.frames) do
        if frame.owner == owner then return frame end
    end
end

local function Keyboard(window, script, value)
    window.search.scripts[script](window.search, value)
end

local function VerifyLaunch(forever)
    local E, calls = NewWorld(forever)
    local NS, S = E.NS, E.S
    local slash = SlashCmdList.MSUFSUITEQUICKACTIONS
    local said, print = {}, NS.Print
    NS.Print = function(text) said[#said + 1] = text end
    E.combat = true
    Check(false, slash(), "launcher blocks combat before LoD")
    Check(0, calls.loads, "no LoD in combat")
    Check(NS.Text("Not available in combat."), said[1], "the combat refusal names only combat")
    E.combat = false
    S.started = false
    Check(false, slash(), "launcher waits for the Suite start")
    Check(NS.Text("Not available on this client."), said[2], "the refusal out of combat names only the client")
    S.started, NS.Print = true, print

    local archive = E:Start("inventoryArchive", { characters = 5, tooltips = false })
    E:Item(0, 1, 123, 2)
    E:Item(0, 2, 999, 3)
    E:Flush()
    NS.ActionBarSnapshots = {}
    NS.Menu = { Open = function(page) calls.menuPage = page return true end }
    assert(slash("action bar setups"))
    local setups = assert(FindWindow(E, S.QuickActions))
    Keyboard(setups, "OnEnterPressed")
    Check("suite_actionbar_setups", calls.menuPage, "setups shortcut opens the dedicated transfer page")
    local characterConfig = S.Config("characterPanel")
    S.instances.characterPanel = { active = true, running = true, config = characterConfig }
    S.OpenCharacterPanelTab = function(tab)
        calls.tab = tab
        return true
    end
    S.Text = function(key) return key == "Reputation" and "Ruf" or key end

    Check(true, slash("Ruf"), "shortcut opens palette")
    Check(1, calls.loads, "runtime loads once")
    local owner = S.QuickActions
    local window = assert(FindWindow(E, owner))
    Check(620, window.width, "quick window is compact")
    Check("reputation", window:Selected().key, "localized action beats archive search")
    Keyboard(window, "OnArrowPressed", "DOWN")
    Check("itemSearch", window:Selected().key, "arrow selects next result")
    Keyboard(window, "OnArrowPressed", "UP")
    Check(true, window.padEnabled, "palette captures gamepad navigation while visible")
    local pad = window.scripts.OnGamePadButtonDown
    pad(window, "PADDDOWN")
    Check("itemSearch", window:Selected().key, "direction pad selects next result")
    pad(window, "PADDUP")
    window.actions[2]:Click()
    Check(true, owner.state.favorites.reputation, "favorite persists per character")
    pad(window, "PAD1")
    Check("reputation", calls.tab, "gamepad confirms the exact character tab")
    Check(false, window:IsShown(), "launcher closes after opening")
    Check(false, window.padEnabled, "closed palette releases the gamepad")
    Check(nil, window.scripts.OnGamePadButtonDown, "closed palette releases the handler")
    Check(nil, owner.state, "launcher releases closed state")

    Check(true, slash(), "reopen with saved state")
    window.tabs[2]:Click()
    Check("reputation", window:Selected().key, "favorites tab restores saved action")
    window.tabs[3]:Click()
    Check("reputation", window:Selected().key, "recents record successful actions")
    window.tabs[1]:Click()
    window.search:SetText("Item 123")
    Check("itemSearch", window:Selected().key, "item result delegates archive query")
    local scans = E.calls.scan
    Keyboard(window, "OnEnterPressed")
    local archiveWindow = assert(FindWindow(E, archive))
    Check(756, archiveWindow.width, "reused tool returns to regular size")
    Check("Item 123", archiveWindow.search:GetText(), "archive opens already filtered")
    Check(1, #archiveWindow.filtered, "archive returns exact matching record")
    Check(scans, E.calls.scan, "typed archive route never scans live bags")
    Check("inventoryArchive", S.CharacterData("quickActions").recent[1], "only action ID saved")
    Check(nil, owner.item.query, "user input is discarded when palette closes")

    Check(true, slash("world map"), "native result opens")
    window.actions[1]:Click()
    Check(1, calls.panels, "native result uses the shared panel owner")
    Check(true, WorldMapFrame:IsShown(), "map is shown")
    slash("world map")
    window.buttons[1].scripts.OnClick(window.buttons[1], "LeftButton")
    window.buttons[1].scripts.OnDoubleClick(window.buttons[1], "LeftButton")
    Check(1, calls.panels, "running same action never hides an open native panel")

    E.disabled = E.secret
    slash("world map")
    window.actions[1]:Click()
    Check(1, calls.panels, "unknown native game rule never opens the map")
    E.disabled = nil
    if forever then
        E.gamepad = true
        slash("world map")
        Check("itemSearch", window:Selected().key, "Forever gamepad excludes unsupported native launch")
        E.gamepad = false
    end

    slash("Ruf")
    local before = calls.tab
    E.combat = true
    Keyboard(window, "OnEnterPressed")
    Check(before, calls.tab, "combat blocks selected result")
    window.scripts.OnEvent(window, "PLAYER_REGEN_DISABLED")
    Check(false, window:IsShown(), "combat closes the launcher")
    E.combat = false
    slash("Ruf")
    NS.DB = {}
    Keyboard(window, "OnEnterPressed")
    Check(false, S.ToolListWindow.IsOpen(archive), "stale profile does not run the selected route")
    Keyboard(window, "OnEscapePressed")
    Check(false, window:IsShown(), "Escape closes the launcher")
    slash()
    window.scripts.OnGamePadButtonDown(window, "PAD2")
    Check(false, window:IsShown(), "gamepad cancel closes the launcher")
    Check(1, calls.loads, "no repeated runtime loads")

    slash("Equipment")
    Check("gear", window:Selected().key, "available equipment shortcut is searchable")
    window.actions[2]:Click()
    characterConfig.showEquipmentTab = false
    slash("Equipment")
    Check("itemSearch", window:Selected().key, "hidden equipment does not appear in search")
    window.tabs[2]:Click()
    Check(nil, window:Selected(), "hidden equipment does not appear in favorites")
    Check(true, owner.state.favorites.gear, "hiding equipment did not erase its favorite")
    characterConfig.showEquipmentTab = true
    slash("Equipment")
    window.tabs[2]:Click()
    Check("gear", window:Selected().key, "restoring equipment restores the favorite")
    Keyboard(window, "OnEnterPressed")
    Check("gear", calls.tab, "the restored favorite opens its exact destination")
end

local function VerifyCharacterRoute(forever)
    local E, calls = NewWorld(forever)
    SlashCmdList.MSUFSUITEQUICKACTIONS()
    local S = E.S
    local visible
    local function Observe(root) visible = root end
    local function Pane()
        return { IsVisible = function() return CharacterFrame:IsShown() end }
    end
    CharacterFrame.IsVisible = CharacterFrame.IsShown
    CharacterFrame.activeSubframe = "ReputationFrame"
    CharacterFrame.HookScript = function() end
    PaperDollFrame, ReputationFrame = Pane(), Pane()
    hooksecurefunc = function() end
    local panel = {
        Host = { Client = E.NS.Client,
            Safety = { HookScript = function(frame, script, callback) return frame:HookScript(script, callback) end } },
        Suite = S,
        Public = S.Public,
        String = S.PublicText,
        CanReplace = function() return not E.combat and not E.gamepad end,
    }
    assert(loadfile(root .. "/MSUF_Suite_CharacterPanel/Routing.lua"))("Test", panel)
    Check(false, S.OpenCharacterPanelTab("gear"), "native-only/basic mode does not route a custom tab")
    panel.Routing.Sync(Observe)
    Check(false, S.OpenCharacterPanelTab("arbitrary"), "unknown character destination refused")
    Check(false, S.OpenCharacterPanelTab(E.secret), "secret character destination refused")
    Check(true, S.OpenCharacterPanelTab("gear"), "read-only equipment target is routed from another native tab")
    Check(CharacterFrame, visible, "native visibility consumer notified")
    Check(1, calls.panels, "character route opens native panel once")
    local _, nativeTab, requested = panel.Routing.TakeTabRequest()
    Check("reputation", nativeTab, "native tab remains unchanged")
    Check("gear", requested, "coalesced consumer receives exact Suite destination")
    Check(nil, select(3, panel.Routing.TakeTabRequest()), "request is consumed once")
    local config = S.Config("characterPanel")
    config.showEquipmentTab = false
    config.hiddenTabs = "gear"
    Check(false, S.OpenCharacterPanelTab("gear"), "hidden equipment refused before opening native")
    Check(1, calls.panels, "hidden route attempted no native writes")
    Check(nil, select(3, panel.Routing.TakeTabRequest()), "hidden route did not queue a stale destination")
    E.combat = true
    Check(false, S.OpenCharacterPanelTab("reputation"), "combat blocks native route")
    Check(1, calls.panels, "combat attempted no native writes")
    -- Unlike an explicit hide in a legacy profile, the optional tab being off
    -- still allows a saved shortcut to the equipment rail on Overview.
    E.combat = false
    config.hiddenTabs = ""
    Check(true, S.OpenCharacterPanelTab("gear"), "equipment rail fallback did not open")
    local _, _, destination, rail = panel.Routing.TakeTabRequest()
    Check("overview", destination, "wrong fallback tab")
    Check("equipment", rail, "wrong fallback rail")
    Check(1, calls.panels, "the equipment rail reopened an already visible panel")
end

VerifyLaunch(false)
VerifyLaunch(true)
VerifyCharacterRoute(false)
VerifyCharacterRoute(true)
print("Suite Quick Actions contract passed for Retail and Forever")
