-- The module switch (Options Menu/ModuleSwitch.lua): a lead page turns its lead alone off and on, a page of many
-- modules turns off exactly the modules it shows that were on and turns those on again, saved off lists only
-- count known ids, Undo that gives a module back counts as on, and a changed state rebuilds the open page.
local root = assert(arg[1])

local function Setup()
    local enabled = {
        cooldownManager = true, nativeCooldownVisibility = true,
        chat = true, chatBubbles = false, keywordAlerts = true, guildChatPrivacy = true, xpBar = true,
    }
    local catalog = {
        cooldownManager = { page = "suite_cooldownManager" },
        nativeCooldownVisibility = { page = "suite_cooldownManager" },
        chat = { page = "suite_chat" }, chatBubbles = { page = "suite_chat" }, keywordAlerts = { page = "suite_chat" },
        guildChatPrivacy = { page = "suite_qualityOfLife" }, xpBar = { page = "suite_qualityOfLife" },
    }
    local owners = { guildChatPrivacy = "suite_chat", xpBar = "suite_hud" }
    local log = { history = 0, confirms = {}, refreshes = 0, rebuilt = {}, invalidated = {}, marks = {} }
    local P = {
        M = {}, T = {}, HM = {}, W = {},
        Tr = function(text) return text end,
        catalog = catalog, feedback = {},
        pages = { { key = "suite_cooldownManager", title = "Cooldown Manager" }, { key = "suite_chat", title = "Chat" } },
        Suite = { DB = { suite = {} } },
        S = { order = { "cooldownManager", "nativeCooldownVisibility", "chat", "chatBubbles", "keywordAlerts",
            "guildChatPrivacy", "xpBar" } },
        combat = false,
        available = { cooldownManager = true },
        QoLOwners = { PageFor = function(id) return owners[id] end },
        GameplayPage = { Relocated = function() return false end },
        PlayerAurasPage = { Relocated = function() return false end, page = "auras3_styling" },
    }
    P.Combat = function() return P.combat end
    P.Available = function(id) return P.available[id] == true end
    P.Get = function(id, key) assert(key == "enabled") return enabled[id] end
    P.S.Set = function(id, key, value)
        assert(key == "enabled" and catalog[id], "wrote " .. tostring(id) .. "." .. tostring(key))
        enabled[id] = value
        return true
    end
    P.SwitchStepLabel = function(name, on) return name .. (on and " on" or " off") end
    P.WithHistory = function(_, _, fn, scope)
        log.history, log.scope = log.history + 1, scope
        return fn()
    end
    P.Confirm = function(key, text, accept)
        log.confirms[#log.confirms + 1] = key .. "|" .. text
        log.question, log.accept = key, accept
    end
    P.HideQuestion = function(key)
        assert(log.question == key, "withdrew the wrong question")
        log.question, log.accept = nil, nil
    end
    P.Refresh = function()
        log.refreshes = log.refreshes + 1
        P.RefreshModulePageShape()
    end
    P.MarkEdited = function(id, values) log.marks[id] = values.enabled end
    P.M.RebuildPageKeepingScroll = function(page) log.rebuilt[#log.rebuilt + 1] = page return true end
    P.M.InvalidatePage = function(page) log.invalidated[#log.invalidated + 1] = page end
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/ModuleSwitch.lua"))("MSUF_Suite_EditorContent", P)
    return P.ModuleSwitch, P, enabled, log
end

-- A lead page.
do
    local Switch, P, enabled, log = Setup()
    assert(Switch.Has("suite_cooldownManager") and Switch.Has("suite_chat"), "switch pages")
    assert(not Switch.Has("suite_qualityOfLife") and not Switch.Has("suite_skin"), "pages without a switch")
    P.available.cooldownManager = false
    assert(Switch.Has("suite_cooldownManager"), "an unavailable lead keeps its saved switch")
    P.available.cooldownManager = true
    assert(Switch.On("suite_cooldownManager"), "lead on")
    P.combat = true
    assert(not Switch.Set("suite_cooldownManager", false) and enabled.cooldownManager, "combat must refuse")
    P.combat = false
    assert(Switch.Set("suite_cooldownManager", false), "lead off")
    assert(enabled.cooldownManager == false and enabled.nativeCooldownVisibility == true,
        "the lead goes off alone: a tool the page hosts keeps running")
    assert(P.Suite.DB.suite.pagesOff == nil, "a lead page keeps no off list")
    assert(log.history == 1 and #log.confirms == 1 and log.confirms[1]:find("^module%-switch%-reload|"),
        "off is one undo step and asks for the reload")
    assert(log.scope == "provider:MSUF_Suite" and log.marks.cooldownManager == true and not log.marks.nativeCooldownVisibility,
        "a Suite undo step that marks the lead edited, so a preset repair keeps it off")
    assert(not Switch.On("suite_cooldownManager"), "lead off reads off")
    assert(not Switch.Set("suite_cooldownManager", false) and log.history == 1, "an unchanged state writes nothing")
    assert(Switch.Set("suite_cooldownManager", true) and enabled.cooldownManager == true, "lead on again")
    assert(#log.confirms == 1 and not log.question, "on withdraws the off question")
end

-- The shared question follows the latest page, including Undo while another page is open.
do
    local Switch, P, enabled, log = Setup()
    Switch.Built("suite_chat")
    Switch.Built("suite_cooldownManager")
    P.M.activeKey = "suite_chat"
    assert(Switch.Set("suite_cooldownManager", false))
    assert(Switch.Set("suite_chat", false))
    local accept = assert(log.accept)
    assert(Switch.Set("suite_cooldownManager", true))
    assert(log.accept == accept, "another page coming back must leave Chat's question intact")
    P.M.activeKey = "suite_cooldownManager"
    enabled.chat = true
    local previous, reloads = ReloadUI, 0
    ReloadUI = function() reloads = reloads + 1 end
    accept()
    ReloadUI = previous
    assert(reloads == 0, "an answer before the refresh must check that Chat is still off")
    P.Refresh()
    assert(not log.question, "Undo restoring a module must withdraw the page's question")
end

-- A page of many modules: the modules it shows (Quality of Life helpers it owns included, not another page's).
do
    local Switch, P, enabled = Setup()
    assert(Switch.Set("suite_chat", false), "chat off")
    assert(not enabled.chat and not enabled.keywordAlerts and not enabled.guildChatPrivacy, "every shown module off")
    assert(enabled.xpBar == true, "a helper another page owns stays on")
    local list = P.Suite.DB.suite.pagesOff.suite_chat
    table.sort(list)
    assert(table.concat(list, " ") == "chat guildChatPrivacy keywordAlerts", "the off list holds only what was on")
    assert(not Switch.On("suite_chat"), "chat reads off")
    assert(Switch.Set("suite_chat", true), "chat on")
    assert(enabled.chat and enabled.keywordAlerts and enabled.guildChatPrivacy and enabled.chatBubbles == false,
        "on gives back exactly what off took")
    assert(P.Suite.DB.suite.pagesOff == nil, "on clears the off list")

    -- Undo gives a module its own switch back: the page counts as on.
    assert(Switch.Set("suite_chat", false))
    enabled.chat = true
    assert(Switch.On("suite_chat"), "a module on again turns the page on")

    -- Saved data: only known module ids count.
    enabled.chat = false
    P.Suite.DB.suite.pagesOff = { suite_chat = { "chat", 7, "notAModule", false } }
    assert(Switch.Set("suite_chat", true) and enabled.chat == true and enabled.notAModule == nil, "saved ids validated")
end

-- Undo of On restores the off list with the modules: undo, profile copies and exports carry
-- Database.PROFILE_SETTINGS (ProfileVariants.BaseSettings, ProfileIO.PrepareTable through CleanPagesOff).
do
    local Suite = { SuiteCatalog = { chat = {}, keywordAlerts = {}, guildChatPrivacy = {} } }
    assert(loadfile(root .. "/MSUF_Suite/Core/Database.lua"))("MSUF_Suite", Suite)
    local Database = Suite.Database
    local function Copy(value)
        if type(value) ~= "table" then return value end
        local out = {}
        for key, item in pairs(value) do out[key] = Copy(item) end
        return out
    end
    local Switch, P, enabled = Setup()
    assert(Switch.Set("suite_chat", false))
    local saved, modules = {}, Copy(enabled)
    for _, key in ipairs(Database.PROFILE_SETTINGS) do saved[key] = Copy(P.Suite.DB.suite[key]) end
    assert(Switch.Set("suite_chat", true) and P.Suite.DB.suite.pagesOff == nil)
    for _, key in ipairs(Database.PROFILE_SETTINGS) do P.Suite.DB.suite[key] = Copy(saved[key]) end
    for id, on in pairs(modules) do enabled[id] = on end
    assert(not Switch.On("suite_chat"), "Undo of On: the page reads off again")
    assert(Switch.Set("suite_chat", true) and enabled.chat and enabled.keywordAlerts and enabled.guildChatPrivacy,
        "Undo of On: On gives the modules back again")
    local clean = Database.CleanPagesOff({ suite_chat = { "chat", 7, "notAModule" }, [3] = {}, suite_hud = "x" })
    assert(#clean.suite_chat == 1 and clean.suite_chat[1] == "chat" and clean[3] == nil and clean.suite_hud == nil,
        "exported off lists keep known ids only")
end

-- A changed state rebuilds the open page and marks another for its next visit.
do
    local Switch, P, enabled, log = Setup()
    Switch.Built("suite_cooldownManager")
    Switch.Built("suite_chat")
    P.M.activeKey = "suite_chat"
    Switch.RefreshShape()
    assert(#log.rebuilt == 0 and #log.invalidated == 0, "no change, no rebuild")
    enabled.cooldownManager = false
    assert(Switch.Set("suite_chat", false))
    Switch.RefreshShape()
    assert(log.rebuilt[1] == "suite_chat" and log.invalidated[1] == "suite_cooldownManager",
        "open page rebuilt, the other invalidated")
    enabled.chat = true
    Switch.RefreshShape()
    Switch.RefreshShape()
    assert(#log.rebuilt == 2, "a cached off card could not return to its editor exactly once")
end

-- When the host declines a rebuild, invalidate once after combat and wait for the next build.
do
    local Switch, P, enabled, log = Setup()
    local page = "suite_cooldownManager"
    P.M.activeKey = page
    P.M.RebuildPageKeepingScroll = function(key) log.rebuilt[#log.rebuilt + 1] = key return false end
    Switch.Built(page)
    enabled.cooldownManager = false
    P.combat = true
    Switch.RefreshShape()
    assert(#log.rebuilt == 0 and #log.invalidated == 0, "combat changed the active page")
    P.combat = false
    Switch.RefreshShape()
    Switch.RefreshShape()
    assert(#log.rebuilt == 1 and log.rebuilt[1] == page, "the failed rebuild was repeated")
    assert(#log.invalidated == 1 and log.invalidated[1] == page, "the stale page must be invalidated once")
end

print("Module switch: lead and many-module pages, off lists, Undo and page rebuilds")
