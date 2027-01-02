local root = assert(arg[1])
local inventory = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")

local function UseRuntimeSafety(env)
    local platform = assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))
    setfenv(platform, setmetatable({
        _G = { MSUF_NS = { Client = { Flavor = "Mainline", IsForever = env.NS.Client.isForever } } },
        issecretvalue = function(value) return value == env.secret end,
        canaccesstable = function(value) return value ~= env.inaccessible end,
    }, { __index = _G }))
    local suite = {}
    platform("MSUF_Suite", suite)
    env.NS.Safety = suite.Safety
end

local function Restock(forever)
    local env = inventory.New(root, forever)
    UseRuntimeSafety(env)
    local supply, price, money, merchant = 50, 100, 10000, "vendor"
    local purchased = {}
    MerchantFrame = env.S.CreateFrame("Frame")
    MerchantFrame.selectedTab = 1
    UnitGUID = function(unit) return unit == "npc" and merchant or "player" end
    canaccesstable = function() return true end
    GetMoney = function() return money end
    GetMerchantItemID = function(index) if index == 1 then return 12 end end
    GetMerchantItemMaxStack = function() return 20 end
    C_MerchantFrame = { GetItemInfo = function()
        return { stackCount = 10, price = price, numAvailable = supply, isPurchasable = true, hasExtendedCost = false }
    end }
    C_Item.GetItemCount = function() return env.bags[0][1].stackCount end
    C_Item.GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, 20 end
    C_Item.GetItemFamily = function() return 0 end
    C_Container.GetContainerNumFreeSlots = function() return env.free, 0 end
    BuyMerchantItem = function(index, quantity) purchased[#purchased + 1] = { index, quantity } end
    env.S.MoneyText = tostring
    env.S.Confirm = function(_, data) env.confirm = data end
    local modules = { NS = env.NS, Suite = env.S }
    env.S.InventoryData = { Bags = function() return {}, {}, true end }
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/RestockPurchase.lua"))("Test", modules)
    local purchase = modules.RestockPurchase
    local owner = { active = true, config = {}, context = {
        After = function() end, Cancel = function() end,
        Event = function(_, event, callback) assert(event == "PLAYER_MONEY"); env.debit = callback end,
        RemoveEvent = function() env.debit = nil end,
    } }
    local row = { key = 1, itemID = 12, name = "Arrows", missing = 31, goldOffer = true }
    env:Item(0, 1, 12, 9)

    purchase.Confirm(owner, row)
    assert(#purchased == 0 and env.confirm.text_arg1 == "Buy 40 × Arrows for 400?", "confirm the rounded quantity and full cost")
    env.confirm.callback()
    assert(#purchased == 1 and purchased[1][2] == 20, "one capped purchase at a time")
    purchase.Delivered(owner)
    assert(#purchased == 1, "unrelated bags update is not acceptance")
    env:Item(0, 1, 12, 29)
    purchase.Delivered(owner)
    assert(#purchased == 1, "a matching quantity without a debit must not queue another buy")
    money = money - 200
    env.debit(owner)
    assert(#purchased == 2 and purchased[2][2] == 20, "matching items and debit unlock the next purchase")
    money = money - 200
    env.debit(owner)
    assert(owner.purchase, "a debit before item delivery must wait")
    env:Item(0, 1, 12, 49)
    purchase.Delivered(owner)
    assert(#purchased == 2 and not owner.purchase, "no more requests after the confirmed order")

    purchase.Confirm(owner, row)
    merchant = "different vendor"
    env.confirm.callback()
    assert(#purchased == 2 and not owner.purchase, "different vendor cannot inherit a confirmation")
    purchase.Confirm(owner, row)
    price = 150
    env.confirm.callback()
    assert(#purchased == 2 and not owner.purchase, "different price requires a new confirmation")
    purchase.Confirm(owner, row)
    env.combat = true
    env.confirm.callback()
    assert(#purchased == 2 and not owner.purchase, "combat cannot spend")
    env.combat, env.confirm, env.free = false, nil, 0
    purchase.Confirm(owner, row)
    assert(not env.confirm and #purchased == 2, "insufficient bag space avoids a partial purchase")
end

local function Receipts(forever)
    local env = inventory.New(root, forever)
    env.NS.Safety = { IsForbidden = function() return false end }
    local capture
    hooksecurefunc = function(name, callback)
        assert(name == "SendMail" and not capture, "hook mail sends once across enable calls")
        capture = callback
    end
    GetSendMailMoney = function() return 14 end
    GetSendMailCOD = function() return 0 end
    local mailbox = MailFrame
    MailFrame = nil
    env:Load("MSUF_Suite_QualityOfLife/Mail/MailReceipts.lua")
    local module = env:Start("mailReceipts", {})
    assert(not module.mailOpen and not module.button, "activation works before the mailbox exists")

    MailFrame = mailbox
    MailFrame:Show()
    env:Emit(module, "MAIL_SHOW")
    local button = assert(module.button)
    assert(module.mailOpen and button:IsShown() and button.parent == mailbox, "opening the mailbox shows its receipts button")
    assert(not module.context.events.MAIL_INBOX_UPDATE, "inbox watched with warning disabled")
    local count = 4
    GetInboxNumItems = function() return count, 10 end
    GetInboxHeaderInfo = function(index)
        assert(index <= count, "read beyond the loaded inbox")
        return nil, nil, nil, "Subject", 0, 0, ({ 1, env.secret, 3, .25 })[index], 1
    end
    InboxItemCanDelete = function(index) return index == 4 end
    SecondsToTime = tostring
    module.config.expiryDays = 1
    module:Refresh()
    assert(module.expiryButton:IsShown() and #module.expiring == 2 and module.expiring[1].key == 4)
    local open, spec = env.S.ToolListWindow.Open
    env.S.ToolListWindow.Open = function(_, view) spec = view end
    module.expiryButton.scripts.OnClick()
    assert(spec.noMatches and not spec.empty and #spec.rows(module) == 2, "expiry list reports empty before selection")
    spec.onHide(module)
    env.S.ToolListWindow.Open = open
    assert(module.expiring[1].detail:find("Will be deleted", 1, true))
    assert(module.expiring[2].detail:find("Will be returned", 1, true))
    count = 0
    env:Emit(module, "MAIL_INBOX_UPDATE")
    assert(not module.expiryButton:IsShown() and #module.expiring == 0)
    env:Emit(module, "MAIL_CLOSED")
    assert(not module.expiring and not module.context.events.MAIL_INBOX_UPDATE)
    module:Disable()
    assert(not module.mailOpen and not button:IsShown(), "disabling hides the receipts button")
    env:Start("mailReceipts", {})
    assert(module.mailOpen and module.button == button and button:IsShown(), "re-enable while the mailbox is already open")

    env.attachments[1] = { id = 12, count = 4 }
    capture("Beta")
    env:Emit(module, "MAIL_FAILED")
    env:Emit(module, "MAIL_SEND_SUCCESS")
    assert(not env.NS.RootDB.suiteSentMail, "failed send must never become a receipt")
    capture("Beta")
    env:Emit(module, "MAIL_SEND_SUCCESS")
    env:Emit(module, "MAIL_SEND_SUCCESS")
    local entries = env.NS.RootDB.suiteSentMail[env.guid]
    assert(#entries == 1 and entries[1].recipient == "Beta" and entries[1].gold == 14)
    assert(entries[1].items[1] == "4 × Item", "attach the original quantity to a single receipt")
    capture(env.secret)
    env:Emit(module, "MAIL_SEND_SUCCESS")
    assert(#entries == 1, "do not display or persist restricted recipient data")
    capture("Stale recipient")
    env.combat = true
    capture("Different recipient")
    env.combat = false
    env:Emit(module, "MAIL_SEND_SUCCESS")
    assert(#entries == 1, "an unreadable send must discard the preceding capture")
    for index = 1, 40 do
        capture("Alt " .. index)
        env:Emit(module, "MAIL_SEND_SUCCESS")
    end
    assert(#entries == 30 and entries[1].recipient == "Alt 40", "keep a bounded newest-first history")
end


local function DialogKeys(forever)
    local env = inventory.New(root, forever)
    local bindings, attrs = {}, {}
    local create = env.S.CreateFrame
    local function Frame(kind, name, parent)
        local frame = create(kind, name, parent)
        frame.name = name
        frame.GetName = function(self) return self.name end
        frame.SetAttribute = function(self, key, value)
            if name then attrs[name] = attrs[name] or {}; attrs[name][key] = value end
        end
        frame.IsVisible = function(self) return self.shown end
        frame.IsEnabled = function() return true end
        frame.IsObjectType = function(self, expected) return self.kind == expected end
        frame.GetTop = function(self) return self.y or 100 end
        frame.GetLeft = function() return 0 end
        frame.ClearAllPoints = function() end
        frame.HookScript = frame.SetScript
        return frame
    end
    env.S.CreateFrame, env.S.CreateFontString = Frame, Frame
    env.S.GamepadUI = function() return false end
    UseRuntimeSafety(env)
    canaccesstable = function(value) return value ~= env.inaccessible end
    UIParent = Frame("Frame")
    QuestFrame, GossipFrame = Frame("Frame"), Frame("Frame")
    QuestFrame:Hide()
    QuestFrameAcceptButton = Frame("Button")
    local first, second = Frame("Button"), Frame("Button")
    first.y, second.y = 100, 80
    local scrollUpdate
    local scroll = {
        ForEachFrame = function(_, visit)
            visit(second, { index = 2, buttonType = "Option", info = {} })
            visit(first, { index = 1, buttonType = "Option", info = {} })
        end,
        RegisterCallback = function(_, event, callback)
            assert(event == "update" and not scrollUpdate)
            scrollUpdate = callback
        end,
        UnregisterCallback = function(_, event)
            assert(event == "update" and scrollUpdate)
            scrollUpdate = nil
        end,
    }
    GossipFrame.GreetingPanel = { ScrollBox = scroll }
    ScrollBoxListMixin = { Event = { OnUpdate = "update" } }
    local hooks = {}
    hooksecurefunc = function(name, callback)
        assert(not hooks[name], "native hooks must be registered only once")
        hooks[name] = callback
    end
    SecureHandlerWrapScript = function() end
    SecureHandlerSetFrameRef = function() end
    local drivers = {}
    RegisterStateDriver = function(_, state) drivers[state] = true end
    UnregisterStateDriver = function(_, state) drivers[state] = nil end
    ClearOverrideBindings = function() bindings = {} end
    SetOverrideBindingClick = function(_, _, key, target) bindings[key] = target end
    GetBindingKey = function() end
    local focus
    GetCurrentKeyBoardFocus = function() return focus end

    env:Load("MSUF_Suite_QualityOfLife/DialogKeys.lua")
    local keys = env:Start("dialogKeys", { useSpace = true, numberChoices = true })
    assert(scrollUpdate, "enable listens for freshly rendered gossip rows")
    assert((keys.context.events.INPUT_DEVICE_INTERFACE_TRANSITION ~= nil) == forever)
    assert(attrs[bindings.SPACE]["*clickbutton1"] == first, "advance delegates to the visible first native row")
    assert(attrs[bindings["1"]]["*clickbutton1"] == first and attrs[bindings["2"]]["*clickbutton1"] == second,
        "number keys follow the rendered row order")
    focus = Frame("EditBox")
    env:Emit(keys, "UPDATE_BINDINGS")
    assert(not bindings.SPACE and not bindings["1"], "input focus releases quest bindings")
    focus = nil
    env:Emit(keys, "GOSSIP_SHOW")
    assert(bindings.SPACE, "reopening grants the keys")

    -- Blizzard's edit boxes report their focus through EventRegistry.
    local function Chat(event, box)
        focus = box
        env:Emit(keys, "ChatFrame.OnEditBox" .. event)
    end
    local box, other = Frame("EditBox"), Frame("EditBox")
    Chat("FocusGained", box)
    assert(not bindings.SPACE and not bindings["1"] and not keys.labels[1].shown, "typing in chat releases the dialog keys")
    env:Emit(keys, "GOSSIP_SHOW")
    env:Flush()
    assert(not bindings.SPACE, "a dialog that updates while the player types took the keys")
    Chat("FocusLost", other)
    env:Flush()
    assert(not bindings.SPACE, "another chat line has the keyboard")
    Chat("FocusLost")
    env:Flush()
    assert(bindings.SPACE and bindings["1"] and keys.labels[1].shown, "the dialog keys did not come back after chat closed")
    Chat("FocusGained", box)
    env.combat = true
    Chat("FocusLost")
    env:Flush()
    assert(not bindings.SPACE, "combat refuses the dialog keys")
    env.combat = false
    env:Emit(keys, "PLAYER_REGEN_ENABLED")
    assert(bindings.SPACE)

    GossipFrame:Hide()
    env:Emit(keys, "GOSSIP_CLOSED")
    assert(not bindings.SPACE and not attrs.MSUFSuiteQuestContinue["*clickbutton1"], "hide clears delegates")
    env:Flush()
    Chat("FocusGained", box)
    Chat("FocusLost")
    assert(not next(env.timers), "closing chat without a dialog rebuilt the keys")

    QuestFrame:Show()
    QuestFrameRewardPanel, QuestFrameCompleteQuestButton = Frame("Frame"), Frame("Button")
    QuestInfoFrame, QuestInfoRewardsFrame = { itemChoice = 0 }, { RewardButtons = { first, second } }
    first.type, second.type = "choice", "choice"
    GetNumQuestChoices = function() return 2 end
    env:Emit(keys, "QUEST_COMPLETE")
    assert(not bindings.SPACE and bindings["1"], "choose a reward before offering to complete the quest")
    QuestInfoFrame.itemChoice = env.secret
    hooks.QuestInfoItem_OnClick()
    assert(not bindings.SPACE and bindings["1"], "an unreadable selection must not complete the quest")
    env.inaccessible = QuestInfoRewardsFrame
    env:Emit(keys, "QUEST_COMPLETE")
    assert(not bindings.SPACE and not bindings["1"], "an inaccessible rewards frame must not provide choices")
    env.inaccessible = nil
    QuestInfoFrame.itemChoice = 1
    hooks.QuestInfoItem_OnClick()
    assert(attrs[bindings.SPACE]["*clickbutton1"] == QuestFrameCompleteQuestButton,
        "choosing the reward immediately enables keyboard completion")
    keys.active = false
    keys:Disable()
    assert(not next(drivers), "disabled dialog keys still have drivers")
    assert(not scrollUpdate and not bindings.SPACE, "disable releases the callback and bindings")
    keys.active = true
    keys:Enable()
    assert(drivers.msufdialog and drivers.visibility, "dialog drivers were not restored")
    assert(scrollUpdate and bindings.SPACE, "re-enabling reconnects the scroll callback and restores bindings")
end


local function BagDetails(forever)
    local env = inventory.New(root, forever)
    local create = env.S.CreateTexture
    env.S.CreateTexture = function(...)
        local texture = create(...)
        texture.SetAtlas = function(self, atlas) self.atlas = atlas end
        return texture
    end
    UseRuntimeSafety(env)
    env.NS.BagsSort, env.NS.BagsView, env.NS.BagsBankView = { ITEM_LEVEL = 1 }, {}, {}
    local post
    Enum.TooltipDataType = { Item = 1 }
    TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end }
    C_PetInfo = { CanPetEatItem = function(id) return id == 601 end }
    C_Item.GetItemUpgradeInfo = function()
        return { currentLevel = 2, maxLevel = 6, maxItemLevel = 255, trackString = "Champion" }
    end
    local config = { showPetFood = forever, showUpgradeTrack = true, upgradeTextSize = 9, upgradeTextColor = "75aaff" }
    local paints = 0
    function env.S.BagsStyleText(label, style, font, size, tint)
        assert(style == config and font == "font" and size == 9 and tint == config.upgradeTextColor)
        paints = paints + 1
    end
    local private = { NS = env.NS, Suite = env.S, BagsModule = { active = true, config = config },
        SlotCache = { KEY = 200 } }
    assert(loadfile(root .. "/MSUF_Suite_Bags/InventoryDetails.lua"))("Test", private)
    local details = private.InventoryDetails
    local item = { itemID = 601, bag = 0, slot = 1, equipLoc = "INVTYPE_HEAD", link = "link" }
    details.Index({ items = { item } }, "")
    assert(item.petFood == (forever and true or nil))
    -- Upgrade ranks are Retail's; a switch saved there reads nothing on Forever.
    assert(item.upgradeCap == (not forever and 255 or nil), "Forever read an upgrade rank")
    local button = env.S.CreateFrame("Button")
    details.Paint(button, item, "font")
    if not forever then
        details.Paint(button, item, "font")
        assert(paints == 1, "an unchanged upgrade label was repainted")
        -- Bags:Refresh invalidates cached label styles once per settings change.
        private.InventoryView, private.BankInventory = { nativeCountFonts = {} }, { buttons = {} }
        private.BagFinance = { labels = {} }
        assert(loadfile(root .. "/MSUF_Suite_Bags/GridView.lua"))("Test", private)
        config.upgradeTextColor = "88ff99"
        private.GridView.ForgetFonts()
        details.Paint(button, item, "font")
        assert(paints == 2, "changing only the upgrade tint was ignored")
    end
    local lines = {}
    GameTooltip = { GetOwner = function() return button end, AddLine = function(_, line) lines[#lines + 1] = line end }
    post(GameTooltip)
    if forever then
        assert(lines[1] == "Your pet can eat this", "food marker should explain its meaning")
        assert(details.overlays[button].petFood.atlas == "UI-PetHappiness")
    else
        assert(lines[2] == "Maximum item level: 255", "bag tooltip exposes Blizzard's upgrade cap")
    end
end


local function BonusRoll()
    local env = inventory.New(root, false)
    UseRuntimeSafety(env)
    local create = env.S.CreateFrame
    local function Frame(...)
        local frame = create(...)
        frame.attrs = {}
        frame.SetAttribute = function(self, key, value) self.attrs[key] = value end
        frame.SetFrameLevel = function() end
        frame.GetFrameLevel = function() return 5 end
        frame.GetFrameStrata = function() return "DIALOG" end
        frame.EnableMouse = function() end
        frame.IsVisible = function(self) return self.shown end
        frame.IsEnabled = function(self) return self.enabled ~= false end
        frame.HookScript = frame.SetScript
        frame.UnregisterEvent = function(self, event) self.events[event] = nil end
        return frame
    end
    env.S.CreateFrame = Frame
    local prompt = Frame("Frame")
    prompt.RollButton, prompt.PassButton = Frame("Button"), Frame("Button")
    BonusRollFrame = { PromptFrame = prompt }
    local registered = false
    UnregisterStateDriver = function(_, state)
        assert(registered and state == "visibility" and not env.combat)
        registered = false
    end
    RegisterStateDriver = function(_, state, driver)
        assert(not registered and not env.combat)
        registered = true
        assert(state == "visibility" and driver:find("[combat]", 1, true), "the overlay drops out during combat")
    end
    GameTooltip = { IsOwned = function() return false end }
    hooksecurefunc = function() end
    env:Load("MSUF_Suite_QualityOfLife/BonusRollConfirm.lua")
    local guard = env:Start("bonusRollConfirm", {})
    assert(guard.rollOverlay.attrs["shift-clickbutton1"] == prompt.RollButton)
    assert(guard.passOverlay.attrs["shift-clickbutton1"] == prompt.PassButton)
    assert(not guard.rollOverlay.attrs.type1 and not guard.passOverlay.attrs.type1,
        "an ordinary click cannot dispatch Roll or Pass")
    prompt:Hide()
    assert(not registered and not guard.container.shown, "closing the native prompt removes its overlays")
    prompt:Show()
    guard:Refresh()
    -- BONUS_ROLL_DEACTIVATE and _ACTIVATE switch Roll without showing the prompt again.
    prompt.RollButton.enabled = false
    guard:Refresh()
    prompt.RollButton.enabled = true
    assert(registered and guard.rollOverlay.shown and guard.passOverlay.shown and guard.container.shown,
        "Roll came back from a server pause without its Shift guard")
    env.combat, guard.active = true, false
    guard:Disable()
    assert(guard.cleanup and guard.cleanup.events.PLAYER_REGEN_ENABLED, "protected cleanup survives module disable")
    guard.cleanup.scripts.OnEvent(guard.cleanup, "PLAYER_REGEN_ENABLED")
    assert(registered and guard.cleanup.events.PLAYER_REGEN_ENABLED)
    env.combat = false
    guard.cleanup.scripts.OnEvent(guard.cleanup, "PLAYER_REGEN_ENABLED")
    assert(not registered and not guard.container.shown, "disabled overlays cannot return after combat")
end


local function SelfBuffKey()
    local env = inventory.New(root, false)
    local create = env.S.CreateFrame
    env.S.CreateFrame = function(...)
        local frame = create(...)
        frame.attrs = {}
        frame.SetAttribute = function(self, key, value) self.attrs[key] = value end
        frame.GetAttribute = function(self, key) return self.attrs[key] end
        return frame
    end
    RegisterStateDriver = function() end
    SecureCmdOptionParse = function() end
    local api = { SyncCursor = function() end }
    local private = { NS = env.NS, Suite = env.S, BuffReminders = api }
    assert(loadfile(root .. "/MSUF_Suite_BuffReminders/Special.lua"))("Test", private)
    api.StyleNotices = function() end
    local entries = {
        { id = 10, kind = "spell", present = false, ally = true },
        { id = 11, kind = "spell", present = false, group = true },
        { id = 12, kind = "spell", present = nil },
        { id = 13, kind = "spell", present = false },
        { id = 14, kind = "spell", present = false },
    }
    local owner = { active = true, config = { selfBuffKey = true }, view = { allowed = true }, list = { entries = entries }, environment = {} }
    api.RefreshSpecialControls(owner)
    local handle = owner.view.selfBuffButton
    local attrs = handle.attrs
    assert(not attrs["*type1"], "the idle binding is unarmed")
    handle.scripts.PreClick(handle, "LeftButton", false)
    assert(attrs["*spell1"] == 13 and attrs.unit == "player" and attrs["*type1"] == "spell",
        "choose the first definitely missing self spell and omit allies and unreadable buffs")
    handle.scripts.PostClick(handle, "LeftButton")
    assert(not attrs["*type1"], "release the action after the native click")
    entries[4].present = true
    handle.scripts.PreClick(handle, "LeftButton", false)
    assert(attrs["*spell1"] == 14, "after the first buff is cast, select the next")
    handle.scripts.PostClick(handle, "LeftButton")
    env.combat = true
    handle.scripts.PreClick(handle, "LeftButton", false)
    assert(not attrs["*type1"], "combat cannot arm the action")
    env.combat = false
    entries[5].present = true
    handle.scripts.PreClick(handle, "LeftButton", false)
    assert(not attrs["*type1"], "all present leaves the binding inert")
end

local function ExperienceBarVisualHide()
    local env = inventory.New(root, false)
    local suite = {
        Suite = env.S,
        Dispatch = function(fn, ...) return fn(...) end,
        HostBridge = { MenuReducedMotion = function() return false end },
    }
    assert(loadfile(root .. "/MSUF_Suite/Core/HUDVisibility.lua"))("Test", suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/ExperienceBarLayout.lua"))("Test", suite)
    local layout = suite.ExperienceBarLayout
    local origCreate = env.S.CreateFrame
    env.S.CreateFrame = function(...)
        local f = origCreate(...)
        function f:SetAllPoints() end
        function f:EnableMouse(on) self.mouse = on end
        return f
    end
    local host = env.S.CreateFrame("Frame")
    host.alpha = 1
    function host:SetAlpha(a) self.alpha = a end
    function host:GetAlpha() return self.alpha end
    function host:CreateAnimationGroup()
        local group = { playing = false }
        function group:CreateAnimation()
            local anim = {}
            function anim:SetSmoothing() end
            function anim:SetFromAlpha(v) self.from = v end
            function anim:SetToAlpha(v) self.to = v end
            function anim:SetDuration(v) self.dur = v end
            function anim:GetSmoothProgress() return 0.5 end
            return anim
        end
        function group:SetScript(name, fn) self[name] = fn end
        function group:Play() self.playing = true end
        function group:Stop() self.playing = false end
        function group:IsPlaying() return self.playing end
        return group
    end
    local visual = layout.CreateVisual(host)
    local scheduled
    local view = {
        host = host, visual = visual, hostVisible = true,
        config = { showOnGain = true, fadeIn = 0.2, fadeOut = 0.3, displaySeconds = 2 },
        context = {
            After = function(_, _, fn) scheduled = fn end,
            Cancel = function() scheduled = nil end,
        },
    }
    layout.ResetVisibility(view, true)
    assert(host:IsShown() and not visual:IsShown() and host:GetAlpha() == 0,
        "showOnGain idle did not hide XP bar visual container")
    layout.Reveal(view)
    assert(visual:IsShown() and scheduled ~= nil, "XP bar reveal did not show visual container")
    host.suiteActivityFade.playing = false
    host:SetAlpha(1)
    scheduled(view)
    assert(host.suiteActivityFade.playing and visual:IsShown(), "fadeOut hid visual before animation finished")
    host.suiteActivityFade.playing = false
    host.suiteActivityFade.OnFinished(host.suiteActivityFade)
    assert(not visual:IsShown() and host:GetAlpha() == 0, "XP bar fadeOut finish did not hide visual container")
end

local function HUDTaxi(forever)
    local env = inventory.New(root, forever)
    local oldTaxi, oldExists, oldMounted = UnitOnTaxi, UnitExists, IsMounted
    local flying, target, reads, paints = false, false, 0, 0
    UnitOnTaxi = function(unit) assert(unit == "player"); reads = reads + 1; return flying end
    UnitExists = function(unit) assert(unit == "target"); return target end
    IsMounted = function() return false end
    env.NS.Client.CancelAuraBuild = function() end
    env.NS.SetHealthMotionFactor = function() end
    env.NS.Dispatch = function(fn) fn() end
    env:Load("MSUF_Suite/Core/HUDVisibility.lua", true)
    env:Load("MSUF_Suite_QualityOfLife/HUDVisibility.lua")
    local hub = env.NS.HUDVisibility
    hub.Register("actionBars", function() paints = paints + 1 end)
    local config = { mode = 4, actionBars = true, onTaxi = true, opacity = 25, delay = 0 }
    local m = env:Start("hudVisibility", config)
    local function Event(event, taxi, alpha, watch)
        flying = taxi
        local before = reads
        env:Emit(m, event, "player")
        assert(hub.Factor("actionBars") == alpha, event .. " left the wrong HUD opacity")
        assert((m.context.events.UNIT_FLAGS ~= nil) == watch, event .. " left the wrong taxi watch")
        assert(reads == before + 1, event .. " must sample the taxi flag exactly once")
    end
    Event("PLAYER_CONTROL_LOST", false, 1, true)
    Event("UNIT_FLAGS", false, 1, true)
    Event("UNIT_FLAGS", true, .25, false)
    Event("PLAYER_CONTROL_GAINED", false, 1, false)
    for _, mode in ipairs({ 4, 3 }) do
        config.mode, target = mode, mode == 3
        Event("PLAYER_CONTROL_LOST", true, .25, false)
        Event("PLAYER_CONTROL_GAINED", true, .25, true)
        local before = paints
        Event("UNIT_FLAGS", true, .25, true)
        Event("UNIT_FLAGS", env.secret, .25, true)
        assert(paints == before, "unrelated flags repainted the HUD")
        Event("UNIT_FLAGS", false, 1, false)
        assert(paints == before + 1, "late landing must restore the HUD once")
    end
    Event("PLAYER_CONTROL_LOST", true, .25, false)
    Event("PLAYER_CONTROL_GAINED", true, .25, true)
    config.onTaxi = false
    m:Refresh()
    assert(not m.context.events.UNIT_FLAGS and hub.Factor("actionBars") == 1, "disabled taxi rule kept watching")
    m:Disable()
    UnitOnTaxi, UnitExists, IsMounted = oldTaxi, oldExists, oldMounted
end

local function ProcAlertsHUDDormancy()
    local env = inventory.New(root, false)
    dofile(root .. "/tools/tests/suite_test_support.lua").QoLStyleFixture(root, env.S)
    local suite = {
        Suite = env.S,
        Dispatch = function(fn, ...) return fn(...) end,
        HostBridge = { MenuReducedMotion = function() return false end },
    }
    assert(loadfile(root .. "/MSUF_Suite/Core/HUDVisibility.lua"))("Test", suite)
    env.NS.HUDVisibility = suite.HUDVisibility
    env.S.Public = function(v) return v ~= nil end
    env.S.Finite = function(v) return type(v) == "number" and v == v end
    env.S.PublicText = function(v) return type(v) == "string" and v or nil end
    env.S.RGB = function() return 1, 1, 1 end
    env.S.Text = function(v) return v end
    env.S.PlaceHost = function() end
    env.S.QoLShapePanel = function() end
    env.S.QoLShapeIcon = function() end
    env.S.PrepareIconTexture = function(t) return t end
    env.S.SetFont = function() end
    local installed
    env.S.Install = function(_, mod) installed = mod end
    local createFrame = env.S.CreateFrame
    env.S.CreateFrame = function(...)
        local f = createFrame(...)
        f.alpha = 1
        function f:SetAlpha(a) self.alpha = a end
        function f:GetAlpha() return self.alpha end
        function f:EnableMouse(on) self.mouse = on end
        function f:SetAllPoints() end
        function f:SetPoint() end
        function f:ClearAllPoints() end
        function f:SetSize() end
        function f:SetFrameStrata() end
        function f:SetDrawEdge() end
        function f:SetDrawBling() end
        function f:SetHideCountdownNumbers() end
        function f:SetCooldown() end
        function f:Clear() end
        function f:CreateTexture()
            local t = { shown = true, alpha = 1 }
            function t:ClearAllPoints() end
            function t:SetAllPoints() end
            function t:SetPoint() end
            function t:SetSize() end
            function t:SetHeight() end
            function t:SetWidth() end
            function t:SetColorTexture() end
            function t:SetTexture() end
            function t:SetAlpha(a) self.alpha = a end
            function t:SetShown(v) self.shown = v == true end
            function t:CreateAnimationGroup()
                local g = { playing = false }
                function g:SetLooping() end
                function g:CreateAnimation()
                    return { SetFromAlpha = function() end, SetToAlpha = function() end,
                        SetDuration = function() end, SetSmoothing = function() end }
                end
                function g:Play() self.playing = true end
                function g:Stop() self.playing = false end
                function g:IsPlaying() return self.playing end
                return g
            end
            return t
        end
        function f:CreateFontString()
            local fs = { shown = true }
            function fs:ClearAllPoints() end
            function fs:SetPoint() end
            function fs:SetText() end
            function fs:SetTextColor() end
            function fs:SetJustifyH() end
            function fs:SetWordWrap() end
            function fs:SetShown(v) self.shown = v == true end
            function fs:Hide() self.shown = false end
            return fs
        end
        return f
    end
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    C_Spell = { GetSpellName = function() return "Test Proc" end, GetSpellTexture = function() return 134400 end }
    C_Secrets = { ShouldSpellAuraBeSecret = function() return false end }
    C_UnitAuras = { GetPlayerAuraBySpellID = function() return { applications = 2, expirationTime = 20, duration = 10 } end }
    canaccesstable = function() return true end
    local events = {}
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/ProcAlerts.lua"))("Test", { NS = env.NS, Suite = env.S })
    local sounds = 0
    env.S.QoLWarningSound = function() sounds = sounds + 1 end
    installed.active = true
    installed.config = { style = 1, mode = 1, spells = "", auraOverrides = "", auraDetails = true, minimumStacks = 0,
        color = "ffffff", pulse = true, pulseSpeed = 440, sound = true }
    installed.context = {
        Event = function(_, ev, cb) events[ev] = cb end,
        RemoveEvent = function(_, ev) events[ev] = nil end,
    }
    GetTime = function() return 10 end
    installed:Enable()
    events.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW(installed, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 12345)
    assert(installed.host:IsShown() and installed.cues[1].pulse:IsPlaying() and events.UNIT_AURA ~= nil and sounds == 1,
        "ProcAlerts did not display active proc cue")
    suite.HUDVisibility.Changed({ procAlerts = true }, 0, false)
    assert(not installed.host:IsShown() and not installed.cues[1].pulse:IsPlaying() and events.UNIT_AURA == nil,
        "HUD 0% did not hide ProcAlerts, stop pulse and unregister UNIT_AURA")
    -- Silent wake where spell name is temporarily unreadable retries silently
    -- even if another glow arrives before the unreadable spell becomes readable.
    local spellReadable = false
    C_Spell.GetSpellName = function(id)
        if id == 12345 then return spellReadable and "Test Proc" or nil end
        return "Other Proc"
    end
    GetTime = function() return 20 end
    suite.HUDVisibility.Changed({ procAlerts = true }, 0.6, false)
    assert(installed.retryCue == true and installed.silentSpells[12345] == true and events.UNIT_AURA ~= nil and sounds == 1,
        "silent HUD wake retry did not track per-spell silence")
    events.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW(installed, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 67890)
    assert(sounds == 2 and installed.silentSpells[12345] == true,
        "new glow broke silence of pending silent wake spell")
    spellReadable = true
    GetTime = function() return 30 end
    events.UNIT_AURA(installed, "UNIT_AURA", "player")
    assert(installed.host:IsShown() and installed.host:GetAlpha() == 0.6 and sounds == 2 and not installed.silentSpells[12345],
        "waking HUD above 0% replayed alert sound for previously active proc")
end

-- Run real list rows and callbacks against the shared inventory UI fixture.
local function MerchantSetup(forever)
    local env = inventory.New(root, forever)
    local S = env.S
    UseRuntimeSafety(env)
    local bought, loaded, classes = {}, {}, 0
    env.inspected, env.costToken = 0, "token1"
    local stock = { "Cloak", "Water", "M\195\188nze [50%]", "Plan", "Steed", "Kite", "Plate", "Ring", "Blade", "Bag", "Boots" }
    local items = { 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21 }
    env.price, env.available, env.items, env.stock = 100, -1, items, stock
    GetMerchantFilter = function() return env.nativeFilter or 0 end
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    canaccesstable = function(t) return t ~= env.inaccessible end
    MerchantFrame = S.CreateFrame("Frame")
    MerchantFrame.selectedTab = 1
    MERCHANT_ITEMS_PER_PAGE, MERCHANT_HIGH_PRICE_COST = 10, 1000
    GetMerchantNumItems = function() return #items end
    GetMerchantItemID = function(i) return items[i] end
    GetMerchantItemLink = function(i) return "item:" .. items[i] end
    GetMerchantItemCostInfo = function(i) return i == 4 and 1 or 0 end
    GetMerchantItemCostItem = function() return 44, 2, nil, env.costToken end
    CreateSimpleTextureMarkup = tostring
    CanAffordMerchantItem = function() return true end
    C_CurrencyInfo = { GetCoinTextureString = tostring }
    C_Heirloom = { IsItemHeirloom = function() return false end, PlayerHasHeirloom = function() return false end }
    C_MountJournal = { GetMountFromItem = function(id) if id == 15 then return 42 end end,
        GetMountInfoByID = function() end }
    C_PetJournal = { GetPetInfoByItemID = function() end }
    PlayerHasToy = function(id) return env.known and id == 16 end
    C_ToyBox = { GetToyInfo = function(id) if id == 16 then return id end end }
    C_TooltipInfo = { GetMerchantItem = function() end }
    Enum.ItemClass = { Armor = 4, Weapon = 2, Recipe = 9 }
    Enum.ItemArmorSubclass = { Cloth = 1, Leather = 2, Mail = 3, Plate = 4 }
    C_Item.IsCosmeticItem = function() return false end
    C_Item.IsItemDataCachedByID = function(id) return not env.waiting or id ~= 20 end
    C_Item.GetItemInfo = function() return nil, nil, 1 end
    C_Item.GetItemInfoInstant = function(id)
        classes = classes + 1
        return id, nil, nil, nil, nil, id == 14 and 9 or id == 17 and 4 or 2, id == 17 and 4 or 1
    end
    C_Item.GetItemSubClassInfo = function(_, sub) return "Armor" .. sub end
    C_Item.RequestLoadItemDataByID = function(id) loaded[id] = (loaded[id] or 0) + 1 end
    C_MerchantFrame = { GetItemInfo = function(i)
        env.inspected = env.inspected + 1
        local name = stock[i]
        if env.waiting and i == 10 then name = nil end
        return { name = name, stackCount = 1, numAvailable = env.available, price = env.price, texture = 42, isPurchasable = true,
            isUsable = true, hasExtendedCost = i == 4 }
    end, IsMerchantItemRefundable = function() return true end }
    ITEM_QUALITY_COLORS = {}
    IsModifiedClick = function() return false end
    BuyMerchantItem = function(i) assert(env.hardware); bought[#bought + 1] = i end
    S.WatchMerchant = function(_, fn) env.update = fn end
    S.UnwatchMerchant, S.HideQuestion, S.CloseOwnedContextMenu = function() end, function() end, function() end
    S.MerchantQuestNeed = function() end
    S.BlizzardText = function(_, value) return value end
    S.Confirm = function(_, data) env.confirm = data end
    local dir = "MSUF_Suite_QualityOfLife/Merchant/"
    env:Load(dir .. "MerchantFilters.lua")
    env:Load(dir .. "MerchantList.lua")
    local m = env:Start("merchantList", { rowHeight = 42, hideKnownOffers = false })
    assert(env.inspected == #m.rows and classes == 0, "inactive merchant filters scanned stock")
    assert(m.filters and m.filters.search, "merchant name search missing")
    return env, m, bought, loaded
end

local function MerchantFilters(forever)
    local env, m, bought, loaded = MerchantSetup(forever)
    local f, row = m.filters, m.rows[1]
    local function Search(query) f.search:SetText(query); env:Flush() end
    local function Choose(name)
        f.category:Click()
        for _, option in ipairs(env.menu) do
            if option[1] == name then option[2](); env:Flush(); return end
        end
        error("missing merchant category " .. name)
    end
    m.panel.scripts.OnMouseWheel(m.panel, -1)
    assert(row.index == 2, "scroll control")
    Search("M\195\156NZE [50%]")
    assert(row.index == 3 and not m.rows[2]:IsShown() and m.offset == 0, "literal localized merchant search")
    local before = env.inspected
    Search("nze")
    assert(env.inspected == before + 1, "typing rescanned stock")
    row:Click("RightButton")
    assert(bought[1] == 3, "filtered purchase lost the merchant index")
    env.price = 101
    row:Click("RightButton")
    env.price, env.available = 100, 0
    row:Click("RightButton")
    env.available, env.items[3] = -1, 23
    row:Click("RightButton")
    assert(#bought == 1, "stale price, stock or identity purchased")
    env.items[3] = 13
    row.scripts.OnMouseDown(row)
    Search("water")
    row:Click("RightButton")
    assert(#bought == 1 and row.index == 2, "recycled row bought on release")
    Search("missing")
    assert(not row:IsShown() and f.empty:IsShown(), "no-result state")
    Choose("Armor4")
    assert(not row:IsShown(), "category ignored query")
    Search("")
    assert(row.index == 7 and not m.rows[2]:IsShown(), "armor subclass")
    Choose("Recipes")
    assert(row.index == 4, "recipe class")
    env.costToken = "token2"
    row:Click("RightButton")
    assert(not env.confirm, "substituted currency shown as old offer")
    env.update(m)
    row:Click("RightButton")
    assert(env.confirm, "extended price did not prompt")
    env.costToken = "token3"
    env:Click(m, env.confirm.callback)
    assert(#bought == 1, "stale confirmation bought")
    Choose("Mounts")
    assert(row.index == 5, "mount category")
    Choose("Toys")
    assert(row.index == 6, "toy category")
    env.known, m.config.hideKnownOffers = true, true
    env.update(m)
    assert(not row:IsShown(), "known offer leaked through filters")
    f.clear:Click()
    env:Flush()
    assert(row.index == 1 and not f.clear:IsShown(), "clear did not restore all categories")
    env.waiting = true
    env.update(m)
    Search("bag")
    assert(loaded[20] == 1 and m.context.events.GET_ITEM_INFO_RECEIVED, "missing offscreen item not requested")
    env.waiting = false
    env:Emit(m, "GET_ITEM_INFO_RECEIVED", 20, true)
    env:Flush()
    assert(row.index == 10 and not m.rows[2]:IsShown(), "offscreen item name never resolved")
    env:Emit(m, "MERCHANT_CLOSED")
    assert(not m.panel:IsShown() and f.search:GetText() == "" and not next(env.timers), "merchant query survived close")
    env.update(m)
    assert(row.index == 1, "new merchant opened filtered")
    env.waiting = true
    Choose("Mounts")
    env:Emit(m, "GET_ITEM_INFO_RECEIVED", 20, false)
    env:Flush()
    assert(row.index == 5 and not m.rows[2]:IsShown(), "an unresolved bag appeared in the mount category")
end

local function MerchantRefresh(forever)
    local env, m, bought, loaded = MerchantSetup(forever)
    local row = m.rows[1]
    env.waiting = true
    m.filters.search:SetText("missing")
    env:Flush()
    assert(loaded[20] == 1, "merchant name lookup not started")
    m.filters.search:SetText("")
    env:Flush()
    assert(m.context.events.GET_ITEM_INFO_RECEIVED, "clearing a query orphaned an offscreen item request")
    MerchantFrame.selectedTab = 2
    env.update(m)
    assert(m.context.events.GET_ITEM_INFO_RECEIVED, "the buyback tab lost an outstanding item request")
    env:Emit(m, "GET_ITEM_INFO_RECEIVED", 20, false)
    assert(not m.context.events.GET_ITEM_INFO_RECEIVED, "hidden list retained the completed request")
    MerchantFrame.selectedTab = 1
    env.update(m)
    m.filters.search:SetText("missing")
    env:Flush()
    assert(m.filters.empty:GetText() == "No matching items", "a failed request left a permanent loading notice")
    row:Click("RightButton")
    local failed = not row:IsShown() and #bought == 0 and not m.context.events.GET_ITEM_INFO_RECEIVED
    m.config.hideKnownOffers = true
    m.filters.search:SetText("bag")
    env:Flush()
    assert(not row:IsShown(), "an unknown name matched a literal query")
    m.filters.search.scripts.OnEscapePressed(m.filters.search)
    env:Flush()
    env.waiting = false
    m.filters.search:SetText("bag")
    env:Flush()
    assert(row.index == 10 and row:IsShown() and loaded[20] == 1, "a late item name was permanently excluded after a failed lookup")
    m.filters.search:SetText("water")
    env:Flush()
    local before = env.inspected
    env.available = 0
    env.update(m)
    local cached = env.inspected == before + 1 and row.index == 2
    IsModifiedClick = function() return true end
    HandleModifiedItemClick = function(link) env.preview = link; return true end
    row.scripts.OnMouseDown(row)
    env.update(m)
    row:Click("LeftButton")
    local previewed = env.preview == "item:12"
    env.preview = nil
    row.scripts.OnMouseDown(row)
    env.items[2], env.items[3], env.stock[2], env.stock[3] = 13, 12, "Other", "Water"
    env:Emit(m, "MERCHANT_UPDATE")
    env.update(m)
    row:Click("LeftButton")
    assert(row.index == 3 and not env.preview, "same-size merchant replacement reused a pressed link")
    env.nativeFilter, env.stock[3], env.stock[5] = 1, "Other", "Water"
    env.update(m)
    assert(row.index == 5, "native merchant filter left the previous index cached")
    assert(failed and cached and previewed, string.format("merchant failed-load=%s cached=%s preview=%s",
        tostring(failed), tostring(cached), tostring(previewed)))
end

local function ActionTrackerSetup(forever)
    local env = inventory.New(root, forever)
    local S = env.S
    local support = dofile(root .. "/tools/tests/suite_test_support.lua")
    support.QoLStyleFixture(root, S)
    support.QoLSquareShapes(S)
    env.NS.AnchorPoints = support.AnchorPoints(root)
    UIParent = S.CreateFrame("Frame")
    local methods = getmetatable(UIParent).__index
    methods.SetScale, methods.SetTexCoord = function() end, function() end
    GetTime = function() return env.now end
    local names, icons = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight" }, {}
    for i = 1, #names do icons[i] = 100 + i end
    C_Spell = {
        GetSpellName = function(id) return names[id] end,
        GetSpellTexture = function(id)
            if not S.Public(id) then return env.secret end
            return icons[id]
        end,
        GetSpellInfo = function() return { name = "Sample", iconID = 777 } end,
    }
    env:Load("MSUF_Suite_QualityOfLife/ActionTracker.lua")
    local m = env:Start("actionTracker", { rows = 5, rowHeight = 24, rowGap = 2, width = 140,
        fontSize = 12, panelOpacity = 90, scale = 100, hideAfter = 0, displayPreset = 1, showNames = true,
        point = 1, x = 0, y = 0 })
    env.combat = true
    local function Cast(id) env:Emit(m, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, id) end
    return env, m, Cast, names, icons
end

local function ActionTrackerRows(forever)
    local parent, spells, time = UIParent, C_Spell, GetTime
    local env, m, cast, names, icons = ActionTrackerSetup(forever)
    local rows, S = m.rows, env.S
    m.config.excludedSpells = "2, 3, 3"
    m:Refresh()
    cast(2)
    cast(3)
    assert(#m.history == 0, "an excluded spell consumed a history row")
    m.config.excludedSpells = ""
    m:Refresh()
    assert(not m.excluded, "clearing the spell list kept the filter")
    for _ = 1, 8 do cast(1) end
    assert(m.host:IsShown() and rows[5].frame:IsShown() and not rows[6].frame:IsShown())
    local writes = { Show = 0, Hide = 0, SetTexture = 0, SetText = 0 }
    local function Count(object, method)
        local fn = object[method]
        object[method] = function(self, ...)
            writes[method] = writes[method] + 1
            return fn(self, ...)
        end
    end
    for _, row in ipairs(rows) do
        Count(row.frame, "Show")
        Count(row.frame, "Hide")
        Count(row.icon, "SetTexture")
        Count(row.name, "SetText")
    end
    local oldest = m.history[8]
    cast(1)
    assert(m.history[1] == oldest and #m.history == 8, "a repeated action must still advance history")
    assert(writes.Show + writes.Hide + writes.SetTexture + writes.SetText == 0, "an unchanged action rewrote the rows")
    names[1] = "Renamed"
    env:Emit(m, "SPELLS_CHANGED")
    cast(1)
    assert(writes.SetText == 1 and writes.SetTexture == 0 and rows[1].name.text == names[1] and rows[2].name.text == "One")
    icons[1] = 501
    env:Emit(m, "SPELL_UPDATE_ICON", 1)
    cast(1)
    assert(writes.SetTexture == 1 and rows[1].icon.texture == 501 and rows[2].icon.texture == 101)
    assert(writes.Show + writes.Hide == 0, "a cast toggled an unchanged number of rows")
    local set, failed = rows[1].icon.SetTexture, false
    rows[1].icon.SetTexture = function(icon, value)
        if not failed then failed = true return false end
        return set(icon, value)
    end
    cast(2)
    assert(failed and rows[1].icon.texture == 501)
    cast(2)
    assert(rows[1].icon.texture == icons[2], "a failed texture assignment was cached")
    rows[1].icon.SetTexture = set
    S.SetActionTrackerSessionHidden(true)
    cast(2)
    assert(not m.host:IsShown())
    S.SetActionTrackerSessionHidden(false)
    assert(m.host:IsShown() and rows[1].name.text == names[2])
    m.config.displayPreset = 2
    m:Refresh()
    cast(env.secret)
    assert(rows[1].private and rows[1].icon.texture == nil and rows[1].name.text == "")
    cast(2)
    assert(not rows[1].private and rows[1].icon.texture == icons[2] and rows[2].private,
        "an identical public icon did not return after a private cast")
    m.config.displayPreset, m.config.rows = 1, 2
    m:Refresh()
    assert(not rows[2].private and rows[2].name.text == names[2] and not rows[3].frame:IsShown())
    m.config.rows = 8
    m:Refresh()
    assert(#m.history == 7 and rows[7].frame:IsShown() and not rows[8].frame:IsShown())
    S.editMode = true
    m:Refresh()
    cast(1)
    assert(rows[1].name.text == "Sample" and not rows[6].frame:IsShown())
    S.editMode = false
    m.config.hideAfter = 2
    m:Refresh()
    assert(rows[1].name.text == names[1] and rows[8].frame:IsShown())
    env.now = env.now + 3
    env:Flush()
    assert(not m.host:IsShown() and not rows[1].frame:IsShown() and #m.history == 0)
    cast(1)
    assert(rows[1].frame:IsShown() and not rows[2].frame:IsShown())
    m:Disable()
    m:Enable()
    assert(not m.host:IsShown() and not rows[1].frame:IsShown())
    cast(1)
    assert(m.host:IsShown() and rows[1].icon.texture == 501 and rows[1].name.text == "Renamed")
    UIParent, C_Spell, GetTime = parent, spells, time
end

MerchantRefresh(false)
MerchantRefresh(true)
MerchantFilters(false)
MerchantFilters(true)
DialogKeys(false)
DialogKeys(true)
Restock(false)
Restock(true)
Receipts(false)
Receipts(true)
BagDetails(false)
BagDetails(true)
BonusRoll()
SelfBuffKey()
ExperienceBarVisualHide()
HUDTaxi(false)
HUDTaxi(true)
ProcAlertsHUDDormancy()
ActionTrackerRows(false)
ActionTrackerRows(true)
do
    local env = inventory.New(root, true)
    local s, slots, scans, held, view = env.S, { 101, 101, 101 }, 0
    Enum.ActionBarSet, Enum.SpellBookSpellBank, Enum.SpellBookItemType = { All = 0 }, { Player = 1 }, { Spell = 2 }
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() scans = scans + 1; return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
        GetSpellBookItemType = function(slot) return 2, slot + 100 end,
        FindSpellBookSlotForSpell = function(spell) return spell - 100, 1 end,
        IsSpellBookItemLowRank = function(slot) return slot == 1 end,
    }
    C_ActionBar = { FindSpellActionButtons = function(id) if id == 101 then return { 1, 2, 3 } end end }
    C_Spell = { GetSpellName = function() return "Fire" end, GetSpellSubtext = tostring,
        PickupSpell = function(id) assert(env.hardware and not env.combat); held = id end }
    GetActionInfo = function(slot) return "spell", slots[slot] end
    GetCursorInfo = function() if held then return "spell", nil, nil, held end end
    PlaceAction = function(slot) held, slots[slot] = slots[slot], held end
    ClearCursor = function() held = nil end
    env.NS.Dispatch = function(fn, ...) return fn(...) end
    s.ToolListWindow.Open = function(_, spec) view = spec end
    env:Load("MSUF_Suite_QualityOfLife/AutoUprank.lua")
    local m = env:Start("autoUprank", { report = true, reviewRanksOnly = true, exceptSpellIDs = "" })
    s.Set = function(_, key, value) m.config[key] = value; m:Refresh(); return true end
    env:Emit(m, "LEARNED_SPELL_IN_SKILL_LINE", 102)
    env:Flush()
    assert(env.message and slots[1] == 101, "rank review should announce without automatic placement")
    m:ReviewRanks()
    local rows, count = view.rows(m), scans
    assert(#rows == 3 and view.noMatches and not view.empty)
    assert(view.rows(m, "fire") == rows and scans == count, "filtering the review rescanned the spell book")
    slots[1] = 999
    env:Click(m, view.actions[1].run, rows[1])
    assert(slots[1] == 999, "a stale review overwrote a replaced slot")
    env:Click(m, view.actions[1].run, rows[2])
    assert(slots[2] == 102 and slots[3] == 101 and not held)
    env:Click(m, view.actions[2].run, rows[3])
    assert(m.config.exceptSpellIDs == "101" and #view.rows(m) == 0, "protected rank stayed eligible")
    view.onHide(m)
    assert(not m.reviewRows)
    m:Disable()
end
-- WoW Forever displays: battleground timers, Ignite, powershift, tracking and totem sets.
do
    local env = dofile(root .. "/tools/tests/comfort_fixture.lua").New(root, true)
    local s, now, known = env.S, 1000, {}
    local quiet = { __index = function(_, key) if type(key) == "string" and key:match("^[A-Z]") then return function() end end end }
    local create = s.CreateFrame
    s.CreateFrame = function(...)
        local frame = setmetatable(create(...), quiet)
        function frame:CreateTexture() return setmetatable(env.Frame("Texture"), quiet) end
        function frame:CreateFontString()
            local text = setmetatable(env.Frame("FontString"), quiet)
            function text:SetFormattedText(format, ...)
                local values = { ... }
                for i = 1, #values do if values[i] == env.secret then values[i], format = "secret", format:gsub("%%d", "%%s") end end
                self:SetText(format:format(unpack(values)))
            end
            return text
        end
        function frame:GetFrameLevel() return 1 end
        function frame:GetParent() return self.parent end
        return frame
    end
    s.CreateTexture = function() return setmetatable(env.Frame("Texture"), quiet) end
    s.CreateFontString = function(parent) return parent:CreateFontString() end
    s.QoLCard = function(_, parent) return s.CreateFrame("Frame", nil, parent), s.CreateTexture(), s.CreateTexture() end
    s.PrepareIconTexture = function(texture) return texture end
    s.QoLStyle = function() return { background = "111111", text = "ffffff", muted = "aaaaaa" } end
    s.QoLStyleText, s.PlaceHost, s.ResolveFont = function() end, function() end, function() return "font" end
    s.Queue, s.CharacterData, s.Dispatch = function(id) env.queued = id end, env.NS.CharacterData, function(fn, ...) return fn(...) end
    s.RegisterOwnedMover = function() end
    env.NS.AnchorPoints = { "CENTER" }
    env.NS.Client.AuraBuildBlocked = function() return false end
    env.NS.Client.CancelAuraBuild, env.NS.Client.RealAurasOnly = function() end, function() end
    local context = env.Context
    function env:Context()
        local ctx = context(self)
        ctx.runs = {}
        function ctx:After(_, fn) self.runs[fn] = true end
        ctx.Ticker = ctx.After
        function ctx:Cancel(fn) self.runs[fn] = nil end
        function ctx:Coalesce(_, fn) return fn end
        return ctx
    end
    function env:Run(m)
        for fn in pairs(m.context.runs) do m.context.runs[fn] = nil; fn(m) end
    end
    GetTime = function() return now end
    BreakUpLargeNumbers = tostring
    RegisterStateDriver, UnregisterStateDriver = function() end, function() end
    Enum = { StatusBarInterpolation = {}, StatusBarTimerDirection = {}, PowerType = { Mana = 0, Energy = 3 } }
    C_DurationUtil = { CreateDuration = function() return setmetatable({}, quiet) end }
    C_Spell = { GetSpellTexture = tostring, GetSpellName = tostring, GetSpellPowerCost = function() return { { type = 0, cost = 100 } } end,
        GetSpellCooldownDuration = function() end }
    C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }

    -- A capture that was already running has no guessed timer; one that starts in sight has.
    local points, instance = { { name = "Farm", textureIndex = 32 }, { name = "Stables", textureIndex = 36 } }, 529
    GetInstanceInfo = function() return "", "pvp", 1, "", 10, 0, false, instance end
    C_AreaPoiInfo = { GetAreaPOIForMap = function(map) assert(map == 1461); return { 1, 2 } end,
        GetAreaPOIInfo = function(_, id) return points[id] end, GetAreaPOISecondsLeft = function() return env.left end }
    env:Load("MSUF_Suite_QualityOfLife/Forever/ForeverBattlegroundTimers.lua")
    local m = env:Start("battlegroundTimers", { point = 1 })
    assert(not m.host:IsShown(), "a capture of unknown age got a timer")
    env.left = 25
    env:Emit(m, "AREA_POIS_UPDATED")
    assert(m.host:IsShown() and m.rows[1].ends == 1025, "the client's late seconds were ignored")
    env.left = nil
    points[1] = { name = "Farm", textureIndex = 31 }
    points[2] = { name = "Stables", textureIndex = 39 }
    env:Emit(m, "AREA_POIS_UPDATED")
    assert(m.host:IsShown() and m.rows[1].node.name == "Stables" and m.rows[1].ends == 1061, "a new capture needs its timer")
    now = 1020
    points[1] = { name = "Farm", textureIndex = 34 }
    env:Emit(m, "AREA_POIS_UPDATED")
    assert(m.rows[1].node.name == "Stables" and m.rows[2].node.name == "Farm" and m.rows[2].ends == 1081, "soonest first")
    points[2] = { name = "Stables", textureIndex = 38 }
    env:Emit(m, "AREA_POIS_UPDATED")
    assert(m.rows[1].node.name == "Farm" and not m.rows[2]:IsShown(), "a taken base kept its timer")
    points[1] = { name = env.secret, textureIndex = env.secret }
    env:Emit(m, "AREA_POIS_UPDATED")
    s.editMode = true
    m:Refresh()
    now = now + 14
    m.rows[1].clock.scripts.OnCooldownDone(m.rows[1].clock)
    assert(m.rows[1].node.name == "Base 1" and m.rows[3]:IsShown(), "Edit Mode lost its samples")
    s.editMode = false
    m:HideEditPreview()
    assert(m.rows[1].node.name == "Farm", "Edit Mode lost a running capture")
    s.editMode = true
    m:Refresh()
    now = 1100
    s.editMode = false
    m:HideEditPreview()
    assert(not m.host:IsShown(), "a capture that ended during Edit Mode came back")
    instance = 0
    env:Emit(m, "PLAYER_ENTERING_WORLD")
    assert(not m.host:IsShown() and not m.context.events.AREA_POIS_UPDATED, "the world needs no battleground event")

    -- Ignite: the tick is read only from a readable aura, and only for events that name it.
    local aura, hidden, reads, updates = { auraInstanceID = 7, points = { 300 } }, false, 0, 0
    canaccesstable = function(value) return value ~= env.secret end
    CreateFrame = s.CreateFrame
    C_Secrets = { ShouldAurasBeSecret = function() return hidden end }
    C_UnitAuras = { GetAuraDataBySpellName = function() reads = reads + 1; return aura end }
    env:Load("MSUF_Suite_QualityOfLife/Forever/ForeverClassCues.lua")
    m = env:Start("igniteTracker", { point = 1 })
    m.container.UpdateAllAuras = function() updates = updates + 1 end
    assert(m.detail.text == "150 per tick", "an Ignite ticks twice")
    local before = reads
    env:Emit(m, "UNIT_AURA", "target", { addedAuras = { { spellId = 5 } }, updatedAuraInstanceIDs = { 3 } })
    assert(reads == before, "a foreign aura must not read Ignite")
    aura = { auraInstanceID = 7, points = { 500 } }
    env:Emit(m, "UNIT_AURA", "target", { updatedAuraInstanceIDs = { 7 } })
    assert(m.detail.text == "250 per tick", "a rolled Ignite kept the old damage")
    aura = nil
    env:Emit(m, "PLAYER_TARGET_CHANGED")
    assert(m.detail.text == "" and updates == 1, "a new target showed the old Ignite")
    hidden = true
    env:Emit(m, "ADDON_RESTRICTION_STATE_CHANGED")
    env:Run(m)
    assert(not m.context.events.UNIT_AURA, "a restricted aura must cost no event")

    -- Furor 5/5: the energy held in Cat Form plus 10 per second outside Bear Form, up to 100.
    -- The rank is a talent rank; mana and energy reach the text through curves, also as secrets.
    local form, rank, power = 1, 0, { [0] = .45, [3] = .4 }
    Enum.LuaCurveType = { Linear = 0, Step = 1 }
    C_CurveUtil = { CreateCurve = function()
        local curve = { points = {} }
        function curve:SetType(kind) self.kind = kind end
        function curve:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
        return curve
    end }
    UnitPowerMax = function() return 1000 end
    UnitPowerPercent = function(_, kind, _, curve)
        local value, result = power[kind], 0
        if value == env.secret then return value end
        for i, point in ipairs(curve.points) do
            local after = curve.points[i + 1]
            if value >= point[1] then result = point[2] end
            if curve.kind == 0 and after and value >= point[1] and value < after[1] then
                return point[2] + (value - point[1]) / (after[1] - point[1]) * (after[2] - point[2])
            end
        end
        return result
    end
    C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end, GetCombatConfigIDForSpecGroup = function() return 9 end }
    C_Traits = { GetConfigInfo = function() return { treeIDs = { 3 } } end, GetTreeNodes = function() return { 20, 21 } end,
        GetNodeInfo = function(_, node) return { entryIDs = { node * 10 }, currentRank = node == 21 and rank or 1 } end,
        GetEntryInfo = function(_, entry) return { definitionID = entry + 1 } end,
        GetDefinitionInfo = function(definition) return { spellID = definition == 211 and 17056 or 5 } end }
    GetShapeshiftFormID = function() return form end
    m = env:Start("powershiftPreview", { point = 1, combatOnly = false })
    assert(not m.host:IsShown() and not m.context.events.UNIT_POWER_UPDATE, "without Furor nothing runs")
    rank = 5
    env:Emit(m, "SPELLS_CHANGED")
    assert(m.host:IsShown() and m.card.value.text == "40" and m.detail.text == "Shifts left: 4" and not next(m.context.runs))
    form = nil
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    assert(next(m.context.runs), "energy grows in caster form")
    now = now + 3
    form = 8
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    now = now + 60
    assert(m.card.value.text == "70" and not next(m.context.runs), "Bear Form adds no energy and needs no ticker")
    form = nil
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    now = now + 60
    for fn in pairs(m.context.runs) do fn(m) end
    assert(m.card.value.text == "100" and not next(m.context.runs), "the ticker must stop at the limit")
    form, power[3], power[0] = 1, env.secret, env.secret
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    env:Emit(m, "UNIT_POWER_UPDATE", "player", "MANA")
    assert(m.card.value.text == "secret" and m.detail.text == "Shifts left: secret", "secret power belongs to the client's text")
    form = nil
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    now = now + 2
    for fn in pairs(m.context.runs) do fn(m) end
    assert(m.card.value.text == "secret", "the client's curve adds the seconds, not Lua")
    form, power[3] = 1, .9
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    form = nil
    env:Emit(m, "UPDATE_SHAPESHIFT_FORM")
    now = now + 2
    for fn in pairs(m.context.runs) do fn(m) end
    assert(m.card.value.text == "100" and not next(m.context.runs), "90 held and two seconds are the limit, not 110")

    -- Tracking: only the player's own change is remembered, not what death or a slow cast clears.
    local tracks, dead, casting = { { spellID = 2383, active = false }, { spellID = 2580, active = false } }, false, false
    UnitIsDeadOrGhost = function() return dead end
    C_Minimap = { GetNumTrackingTypes = function() return #tracks end, GetTrackingInfo = function(i) return tracks[i] end,
        SetTracking = function(i, on) if casting then casting = i else tracks[i].active = on end end }
    env:Load("MSUF_Suite_QualityOfLife/Forever/ForeverTracking.lua")
    m = env:Start("foreverTracking", {})
    env:Run(m)
    tracks[1].active = true
    env:Emit(m, "MINIMAP_UPDATE_TRACKING")
    dead = true
    env:Emit(m, "PLAYER_DEAD")
    tracks[1].active = false
    env:Emit(m, "MINIMAP_UPDATE_TRACKING")
    dead, casting = false, true
    env:Emit(m, "PLAYER_UNGHOST")
    env:Run(m)
    env:Emit(m, "MINIMAP_UPDATE_TRACKING")
    assert(casting == 1 and env.NS.CharacterData("foreverTracking")[2383], "the pending cast erased the saved tracking")
    tracks[casting].active, casting = true, false
    env:Emit(m, "MINIMAP_UPDATE_TRACKING")
    assert(tracks[1].active and not tracks[2].active, "death lost the tracking")
    tracks[1].active = false
    env:Emit(m, "MINIMAP_UPDATE_TRACKING")
    assert(not next(env.NS.CharacterData("foreverTracking")), "the player's own switch off must stay off")

    -- Totem sets: page 12 holds four slots per set; secure buttons change only outside combat.
    local chosen = {}
    SHAMAN_TOTEM_PRIORITIES, NONE = { 2, 1, 3, 4 }, "None"
    GetMultiCastTotemSpells = function(totem) if totem ~= 4 then return 100 + totem end end
    SetMultiCastSpell = function(slot, spell) chosen[slot] = spell end
    C_ActionBar = { GetMultiCastBarIndex = function() return 12 end, GetActionTexture = tostring,
        GetActionCooldownDuration = function() end }
    known[66842], known[66844] = true, true
    env:Load("MSUF_Suite_QualityOfLife/Forever/ForeverTotemSets.lua")
    m = env:Start("totemSets", { point = 1, buttonSize = 30, spacing = 2, scale = 100 })
    assert(m.count == 2 and m.columns == 4 and m.rows[2][1].attrs.spell == 66844, "one row per learned set")
    assert(m.rows[1][2].attrs.action == 134 and m.rows[2][3].attrs.action == 141 and not m.rows[1][5]:IsShown())
    s.ContextMenu = function(_, build)
        build(nil, { CreateRadio = function(_, _, _, choose, data) if data.spell ~= 0 then choose(data) end end })
    end
    m.rows[2][3].scripts.PostClick(m.rows[2][3], "RightButton")
    assert(chosen[141] == 101, "a right click must fill its own slot")
    env:Combat(true)
    known[66843] = true
    env:Emit(m, "SPELLS_CHANGED")
    assert(env.queued == "totemSets" and m.count == 2, "a secure layout in combat")
    env:Combat(false)
    m:Refresh()
    assert(m.count == 3)
end
print("practical QoL: restock, sent mail, dialogue keys, bags, bonus roll, self-buff key, XP visual hide and ProcAlerts HUD dormancy passed")
