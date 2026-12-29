-- Quest dialog keys (MSUF_Suite_QualityOfLife/DialogKeys.lua) on pages that Blizzard changes without a quest
-- event (Blizzard_UIPanels_Game/Mainline/QuestFrame.lua, the same on Retail and Forever):
--   * the offer page disables Accept while its text fades in and enables it from its OnUpdate, seconds after
--     QUEST_DETAIL ("Instant Quest Text" off) or in the first frame (on): from then on Space accepts;
--   * while the text fades Space stays the game's key, and nothing is looked up again until Accept is ready;
--   * an open greeting page hands out its title buttons again on every QUEST_LOG_UPDATE, to other rows.
local root = assert(arg[1])
local inventory = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")
local Secure = dofile(root .. "/tools/tests/secure_click.lua")
local FRAME, READING = 1 / 60, 6

local function World(forever, timersFirst)
    local env = inventory.New(root, forever)
    local W = { bindings = {}, lookups = 0 }
    env.NS.Safety = { IsForbidden = function() return false end,
        Field = function(object, key) return object and object[key] end }
    env.S.GamepadUI = function() return false end

    local create = env.S.CreateFrame
    local function Frame(kind, name, parent)
        local frame = create(kind, name, parent)
        frame.name, frame.attrs, frame.enabled = name, {}, true
        local function Set(self, enabled)
            if self.enabled == enabled then return end
            self.enabled = enabled
            local script = self.scripts[enabled and "OnEnable" or "OnDisable"]
            if script then script(self) end
        end
        function frame:Enable() Set(self, true) end
        function frame:Disable() Set(self, false) end
        function frame:IsEnabled() return self.enabled end
        function frame:GetName() return self.name end
        function frame:SetAttribute(key, value) self.attrs[key] = value end
        function frame:GetTop() return self.top or 100 end
        function frame:GetLeft() return 0 end
        function frame:ClearAllPoints() self.at = nil end
        function frame:SetPoint(_, relative) self.at = relative end
        if name then _G[name] = frame end
        return frame
    end
    env.S.CreateFrame = Frame
    env.S.CreateFontString = function(parent) return Frame("FontString", nil, parent) end
    Frame("Frame", "UIParent")
    for _, name in ipairs({ "QuestFrame", "GossipFrame" }) do Frame("Frame", name, UIParent):Hide() end
    local panels = {}
    for _, page in ipairs({ "Detail", "Reward", "Progress", "Greeting" }) do
        panels[page] = Frame("Frame", "QuestFrame" .. page .. "Panel", QuestFrame)
        panels[page]:Hide()
    end
    Frame("Button", "QuestFrameAcceptButton", panels.Detail).label = "Accept"

    QuestInfo_Display, QuestInfoItem_OnClick = function() end, function() end
    hooksecurefunc = function(name, hook)
        local original = assert(_G[name], name)
        _G[name] = function(...)
            original(...)
            hook(...)
        end
    end
    UnregisterStateDriver = function() end
    SecureHandlerWrapScript, SecureHandlerSetFrameRef, RegisterStateDriver = function() end, function() end, function() end
    ClearOverrideBindings = function() W.bindings = {} end
    SetOverrideBindingClick = function(_, _, key, name) W.bindings[key] = _G[name] end
    GetBindingKey = function() return W.ownKey end
    -- Asked once by every lookup of the page's buttons.
    GetCurrentKeyBoardFocus = function()
        W.lookups = W.lookups + 1
        return W.typing
    end

    local fade
    local function Page(name)
        fade = nil
        for page, panel in pairs(panels) do panel:SetShown(page == name) end
    end
    local function Update()
        if not fade then return end
        fade = fade - FRAME
        if fade > 0 then return end
        fade = nil
        QuestFrameAcceptButton:Enable()
    end
    -- The client's order of timers and OnUpdate within a frame must not matter.
    function W.Frame()
        if timersFirst then env:Flush() end
        Update()
        if not timersFirst then env:Flush() end
    end
    function W.Read(seconds)
        for _ = 1, seconds / FRAME do W.Frame() end
    end
    -- QUEST_DETAIL: QuestFrameDetailPanel_OnShow lays the text out before it disables Accept.
    function W.Offer(instant)
        Page("Detail")
        QuestInfo_Display()
        QuestFrameAcceptButton:Disable()
        fade = instant and 0 or READING
        QuestFrame:Show()
        env:Emit(W.keys, "QUEST_DETAIL")
    end
    function W.Close()
        Page()
        QuestFrame:Hide()
        env:Emit(W.keys, "QUEST_FINISHED")
    end

    -- Released title buttons go on a stack (Blizzard_SharedXMLBase/Pools.lua), so the next rows get other ones.
    local rows, spare, active, titles = {}, {}, {}, {}
    panels.Greeting.titleButtonPool = { EnumerateActive = function() return pairs(active) end }
    function QuestFrameGreetingPanel_OnShow()
        for index = 1, #rows do
            rows[index]:Hide()
            spare[#spare + 1], active[rows[index]] = rows[index], nil
        end
        rows = {}
        for index, title in ipairs(titles) do
            local button = table.remove(spare) or Frame("Button", nil, panels.Greeting)
            button.label, button.top, rows[index], active[button] = title, 100 - index * 20, button, true
            button:Show()
        end
    end
    -- QuestFrame.xml binds the function itself: opening the page does not run a hook on the global.
    local OnShow = QuestFrameGreetingPanel_OnShow
    function W.Greet(...)
        titles = { ... }
        Page("Greeting")
        OnShow()
        QuestFrame:Show()
        env:Emit(W.keys, "QUEST_GREETING")
        W.Frame()
    end
    function W.LogUpdate(...)
        titles = { ... }
        QuestFrameGreetingPanel_OnShow(panels.Greeting)
    end

    -- What a key does: "game" without a binding, else the click its secure button passes on.
    -- held: the modifiers of the player's own key (W.ownKey), still down when the button acts.
    function W.Press(key, held)
        local proxy = key == W.ownKey and MSUFSuiteQuestContinue or W.bindings[key]
        if not proxy then return "game" end
        local target = Secure.Read(proxy.attrs, "type", "LeftButton", held) == "click"
            and Secure.Read(proxy.attrs, "clickbutton", "LeftButton", held)
        return target and target:IsVisible() and target:IsEnabled() and target.label or "nothing"
    end
    function W.Emit(event) env:Emit(W.keys, event) end
    function W.Pending() return next(env.timers) ~= nil end
    env:Load("MSUF_Suite_QualityOfLife/DialogKeys.lua")
    W.env, W.keys = env, env:Start("dialogKeys", { useSpace = true, numberChoices = true })
    W.Frame()
    return W
end

local function Offers(client, W)
    local env, keys = W.env, W.keys
    local function Check(key, expected, message)
        local got = W.Press(key)
        assert(got == expected, client .. ": " .. message .. " (" .. key .. " -> " .. got .. ")")
    end
    for offer = 1, 2 do
        W.Offer(false)
        W.Frame()
        local lookups = W.lookups
        W.Read(READING - 1)
        Check("SPACE", "game", "a fading offer took Space")
        assert(W.lookups == lookups, client .. ": the fading text kept the dialog keys busy")
        W.Read(1.5)
        assert(QuestFrameAcceptButton:IsEnabled(), "the text has faded in")
        Check("SPACE", "Accept", "Space does not accept offer " .. offer .. " after its text has faded in")
        assert(W.lookups == lookups + 1, client .. ": one lookup finds the ready Accept button")
    end
    W.Close()
    W.Frame()
    Check("SPACE", "game", "a closed offer kept Space")

    W.Offer(true)
    W.Frame()
    W.Frame()
    Check("SPACE", "Accept", "Space does not accept an offer with instant text")
    W.Close()

    for _, held in ipairs(Secure.MODIFIERS) do
        W.ownKey = held:upper() .. "F"
        W.Offer(false)
        W.Read(READING + 0.5)
        assert(W.Press(W.ownKey, held) == "Accept" and not W.bindings.SPACE,
            client .. ": the player's own advance key does not accept the offer (" .. W.ownKey .. " -> " .. W.Press(W.ownKey, held) .. ")")
        W.Close()
        assert(W.Press(W.ownKey, held) == "nothing", client .. ": a closed offer stayed on " .. W.ownKey)
    end
    W.ownKey = nil

    W.Offer(false)
    env.combat = true
    W.Emit("PLAYER_REGEN_DISABLED")
    W.Read(READING + 0.5)
    Check("SPACE", "game", "an offer that became ready in combat took Space")
    env.combat = false
    W.Emit("PLAYER_REGEN_ENABLED")
    Check("SPACE", "Accept", "Space did not come back after combat")

    W.Offer(false)
    W.typing = {}
    W.Read(READING + 0.5)
    Check("SPACE", "game", "an offer that became ready took Space from the chat line")
    W.typing = nil
    W.Emit("ChatFrame.OnEditBoxFocusLost")
    Check("SPACE", "Accept", "Space did not come back after chat")
    W.Close()
    W.Frame()
    -- The PvP question enables Accept when it closes, also behind a closed quest window.
    QuestFrameAcceptButton:Disable()
    QuestFrameAcceptButton:Enable()
    W.Frame()
    Check("SPACE", "game", "a closed quest window took Space")

    W.Offer(false)
    W.Frame()
    keys.active = false
    keys:Disable()
    W.Read(READING + 0.5)
    QuestFrameAcceptButton:Disable()
    QuestFrameAcceptButton:Enable()
    assert(not W.Pending() and not next(W.bindings), client .. ": the switched-off keys follow the offer")
    keys.active = true
    keys:Enable()
    Check("SPACE", "Accept", "switching the keys on found no offer")
    W.Close()
end

local function Greeting(client, W)
    local env, keys = W.env, W.keys
    local function Rows(message, ...)
        local count = select("#", ...)
        for index = 1, count do
            local title, label = (select(index, ...)), keys.labels[index]
            assert(W.Press(tostring(index)) == title, client .. ": " .. message .. ": key " .. index .. " opens "
                .. W.Press(tostring(index)) .. " instead of " .. title)
            assert(label.shown and label.at.label == title, client .. ": " .. message .. ": number " .. index .. " is on another row")
        end
        assert(W.Press("SPACE") == ((...) or "game"), client .. ": " .. message .. ": Space opens " .. W.Press("SPACE"))
        assert(W.Press(tostring(count + 1)) == "game", client .. ": " .. message .. ": a key without a row is taken")
        local extra = keys.labels[count + 1]
        assert(not extra or not extra.shown, client .. ": " .. message .. ": a number without a row stayed")
    end
    W.Greet("Wolves", "Boars", "Bears")
    Rows("the opened list", "Wolves", "Boars", "Bears")
    W.LogUpdate("Wolves", "Boars", "Bears")
    Rows("the same list again", "Wolves", "Boars", "Bears")
    W.Frame()
    W.LogUpdate("Boars", "Bears", "Spiders", "Kobolds")
    Rows("a longer list", "Boars", "Bears", "Spiders", "Kobolds")
    W.LogUpdate("Kobolds")
    Rows("a shorter list", "Kobolds")

    env.combat = true
    W.Emit("PLAYER_REGEN_DISABLED")
    local lookups = W.lookups
    W.LogUpdate("Wolves", "Boars")
    assert(W.lookups == lookups and not keys.labels[1].shown, client .. ": a list renewed in combat got its numbers")
    env.combat = false
    W.Emit("PLAYER_REGEN_ENABLED")
    Rows("the list after combat", "Wolves", "Boars")
    W.Frame()

    keys.active = false
    keys:Disable()
    W.LogUpdate("Bears", "Wolves")
    assert(not next(W.bindings) and not keys.labels[1].shown and not W.Pending(), client .. ": the switched-off keys follow the list")
    keys.active = true
    keys:Enable()
    W.Frame()
    lookups = W.lookups
    W.LogUpdate("Wolves", "Bears")
    Rows("the list of the keys switched on again", "Wolves", "Bears")
    assert(W.lookups == lookups + 1 and not W.Pending(), client .. ": one new list needs one lookup")
    W.Close()
end

for _, forever in ipairs({ false, true }) do
    for _, timersFirst in ipairs({ false, true }) do
        local client = (forever and "Forever" or "Retail") .. (timersFirst and ", timers before OnUpdate" or ", OnUpdate before timers")
        Offers(client, World(forever, timersFirst))
        Greeting(client, World(forever, timersFirst))
    end
end
print("PASS suite_qol_dialog_keys_contract")
