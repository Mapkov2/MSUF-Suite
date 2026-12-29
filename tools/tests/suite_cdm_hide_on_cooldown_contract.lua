-- "Hide on cooldown" and "Hide when no charges are ready" take the icon away while its cooldown runs. The client
-- sends no event at a cooldown's end (CooldownViewer.lua, TriggerAvailableAlert) and a Cooldown frame reports its
-- end only while it is drawn, so the icon must come back without the help of either, and an icon hidden for another
-- reason still plays its ready alerts. Real event controller, layout and time layer, on both clients.
local root = assert(arg[1], "suite root required")
local support = dofile(root .. "/tools/tests/suite_bh3_state_support.lua")
local globals = {}
for key, value in pairs(_G) do globals[key] = value end

local CHECKS = [=[
do (function()
    Suite.Client.isForever = HIDE_ON_COOLDOWN.forever
    local SPELL, OTHER, POTION = 104, 102, 212265
    -- A frame of the client: a running swipe that is drawn says once that its time is over.
    function Widget:SetCooldownFromDurationObject(duration, clearIfZero)
        self.calls.swipe = (self.calls.swipe or 0) + 1
        self.running = not (duration.length == 0 and clearIfZero) and { start = duration.start, length = duration.length } or nil
    end
    local function Drawn(frame)
        while frame do
            if not frame.shown then return false end
            frame = frame.parent
        end
        return true
    end
    local function Wait(seconds)
        for _ = 1, seconds * 2 do
            Run(.5)
            for i = 1, #all do
                local frame, run = all[i], all[i].kind == "Cooldown" and all[i].running
                if run and run.start + run.length <= now and Drawn(frame) then
                    frame.running = nil
                    if frame.scripts.OnCooldownDone then frame.scripts.OnCooldownDone(frame) end
                end
            end
            Run()
        end
    end
    local ready, alerts = C.Alerts.Ready, {}
    C.Alerts.Ready = function(entry, ...)
        alerts[entry.key] = (alerts[entry.key] or 0) + 1
        return ready(entry, ...)
    end
    local sounds = 0
    PlaySoundFile = function() sounds = sounds + 1 return true end

    local keys = Suite.CDM.KEYS.ess
    local config = S.Config(ID)
    config.captured, config.defaultsVersion = true, Suite.CDM.DEFAULTS_VERSION
    config.readyGlowCombat = false
    module.config, module.context, module.active = config, S.NewContext(ID), true
    module:Enable()
    Run()
    S.states[ID].active = true
    Wait(3)
    local function Step(key, value)
        config[key] = value
        module:Refresh()
        Run()
    end
    local function Spells(entries) Step("spellsData", assert(Codec.EncodeSpells({ e = entries }))) end
    local function Seen(key) return Drawn(C.entries[key].icon) end
    -- Whether any swipe runs, or one of that length.
    local function Running(length)
        for i = 1, #all do
            local run = all[i].kind == "Cooldown" and all[i].running
            if run and (not length or run.length == length) then return true end
        end
        return false
    end
    -- One event for the spell, as a cast, a reset or a changed cooldown sends it.
    local function Cooldown(spell, length)
        cdState[spell] = length and { start = now, length = length } or nil
        Fire("SPELL_UPDATE_COOLDOWN", spell, spell)
        Run()
    end
    local function Fight(on)
        if on then Fire("PLAYER_REGEN_DISABLED") end
        combat = on
        if not on then Fire("PLAYER_REGEN_ENABLED") end
        Wait(1)
    end

    -- Without the choice the icon's own swipe reports the end, and nothing else runs.
    local before = created.Cooldown
    Cooldown(SPELL, 20)
    Wait(19)
    assert(Seen("b14") and C.entries.b14.cooling and not alerts.b14, "the plain icon ended its cooldown early")
    Wait(2)
    assert(not C.entries.b14.cooling and alerts.b14 == 1 and created.Cooldown == before, "the plain icon's own swipe reports the end")

    for _, fight in ipairs({ false, true }) do
        for _, reserve in ipairs({ 2, 3 }) do
            local where = (fight and " in combat" or " out of combat") .. (reserve == 2 and ", space kept" or ", gap closed")
            Spells({ b14 = { hideCooling = true, reserve = reserve, sound = "file:123", readyGlow = true } })
            local entry = C.entries.b14
            if fight then Fight(true) end
            alerts.b14, sounds = nil, 0
            Cooldown(SPELL, 20)
            assert(not Seen("b14"), "the icon stayed" .. where)
            Wait(19)
            assert(not Seen("b14") and not alerts.b14, "the icon came back early" .. where)
            Wait(2)
            assert(Seen("b14") and not entry.cooling, "the icon stays away after its cooldown ended" .. where)
            assert(alerts.b14 == 1 and sounds == 1 and entry.icon.gReady, "no single ready sound and glow at the end" .. where)
            Wait(5)
            assert(alerts.b14 == 1 and sounds == 1, "the end was reported again" .. where)

            -- A reset, and a new cast right after it: the first end is gone.
            Cooldown(SPELL, 20)
            Wait(5)
            Cooldown(SPELL)
            assert(Seen("b14") and alerts.b14 == 2, "a reset did not show the icon" .. where)
            assert(not Running(), "a reset left the cooldown running" .. where)
            Wait(5)
            Cooldown(SPELL, 20)
            Wait(12)
            assert(not Seen("b14") and entry.cooling and alerts.b14 == 2, "the end of a reset cooldown ended the new one" .. where)
            Wait(9)
            assert(Seen("b14") and alerts.b14 == 3, "the second cooldown did not end" .. where)

            -- Shortened and prolonged while it runs.
            Cooldown(SPELL, 20)
            Wait(2)
            Cooldown(SPELL, 6)
            Wait(7)
            assert(Seen("b14") and alerts.b14 == 4, "a shortened cooldown kept its old end" .. where)
            Cooldown(SPELL, 6)
            Wait(2)
            Cooldown(SPELL, 20)
            Wait(10)
            assert(not Seen("b14") and alerts.b14 == 4, "a prolonged cooldown kept its old end" .. where)
            Wait(11)
            assert(Seen("b14") and alerts.b14 == 5, "a prolonged cooldown did not end" .. where)
            if fight then Fight(false) end
        end
    end

    -- With the global cooldown on the swipe the real end still counts, also when one runs just then.
    Spells({ b14 = { hideCooling = true, showGCD = true } })
    Fight(true)
    Cooldown(SPELL, 20)
    Wait(19.5)
    assert(not Seen("b14"))
    steady = { info = { isActive = true, isOnGCD = true, isEnabled = true, startTime = SECRET_NUM, duration = SECRET_NUM },
        duration = NewDuration(true, now, 1.5) }
    Wait(1)
    assert(Seen("b14") and not C.entries.b14.cooling, "an icon that shows the global cooldown stays away")
    steady = nil
    Wait(2)
    Fight(false)

    -- The choice goes while the icon is away: its own swipe takes over, and the old end is no end of a newer cooldown.
    Spells({ b14 = { hideCooling = true } })
    alerts.b14 = nil
    Cooldown(SPELL, 20)
    Wait(5)
    Spells({})
    assert(Seen("b14") and C.entries.b14.cooling, "without the choice the icon shows its cooldown")
    Wait(5)
    Cooldown(SPELL, 30)
    Wait(12)
    assert(C.entries.b14.cooling and not alerts.b14, "the hidden icon's cooldown ended the one on screen")
    Wait(19)
    assert(not C.entries.b14.cooling and alerts.b14 == 1)

    -- A sample on the icon (Edit Mode, options page) is not touched.
    Spells({ b14 = { hideCooling = true } })
    Cooldown(SPELL, 10)
    local rearm, rearms = C.Preview.Rearm, 0
    C.Preview.Rearm = function() rearms = rearms + 1 end
    local entry = C.entries.b14
    entry.icon.pvHold = true
    C.Time.Simulate(entry, NewDuration(false, now, 60))
    Wait(11)
    assert(rearms == 0 and entry.icon.sim, "the end of the live cooldown restarted the sample")
    C.Preview.Rearm, entry.icon.pvHold = rearm, nil
    C.Time.Simulate(entry, nil)
    C.Layout.Request(entry.slot)
    Run()
    assert(Seen("b14"), "the icon is ready when the sample goes")

    -- Items run on the plain numbers of their category.
    Spells({ b52 = { hideCooling = true } })
    C_Spell.categoryCooldowns[POTION] = { startTime = now, duration = 30, isEnabled = true, modRate = 1 }
    Fire("SPELL_UPDATE_COOLDOWN")
    Run()
    assert(not Seen("b52"), "the potion stayed")
    Wait(31)
    assert(Seen("b52"), "the potion stays away after its cooldown ended")
    -- Its times turn secret in a fight, only the flags stay readable.
    C_Spell.categoryCooldowns[POTION] = { startTime = now, duration = 30, isEnabled = true, modRate = 1 }
    Fire("SPELL_UPDATE_COOLDOWN")
    Wait(5)
    local info = { startTime = SECRET_NUM, duration = SECRET_NUM, isEnabled = true, modRate = SECRET_NUM, isActive = true, isOnGCD = false }
    C_Spell.categoryCooldowns[POTION] = info
    Fire("SPELL_UPDATE_COOLDOWN")
    Wait(24)
    assert(not Seen("b52"), "the potion came back early")
    info.isActive = false
    Wait(2)
    assert(Seen("b52"), "the potion stays away because its times turned secret")
    -- Used in combat, its cooldown starts when the fight is over: until then there is no end to wait for.
    C_Spell.categoryCooldowns[POTION] = { startTime = now, duration = 30, isEnabled = true, modRate = 1 }
    Fire("SPELL_UPDATE_COOLDOWN")
    Wait(5)
    C_Spell.categoryCooldowns[POTION] = { startTime = now, duration = 30, isEnabled = false, modRate = 1 }
    Fire("SPELL_UPDATE_COOLDOWN")
    Wait(40)
    Fire("SPELL_UPDATE_COOLDOWN")
    Wait(1)
    assert(not Seen("b52") and not Running(), "a held potion came back or runs a cooldown")
    C_Spell.categoryCooldowns[POTION] = { startTime = now, duration = 30, isEnabled = true, modRate = 1 }
    Fire("SPELL_UPDATE_COOLDOWN")
    Wait(29)
    assert(not Seen("b52"))
    Wait(2)
    assert(Seen("b52"), "the held potion stays away after its cooldown ended")
    C_Spell.categoryCooldowns[POTION] = nil

    -- An icon that leaves its bar takes nothing along: the next spell on it keeps its own cooldown.
    Spells({ b14 = { hideCooling = true }, b12 = { hideCooling = true } })
    Cooldown(SPELL, 10)
    local icon = C.entries.b14.icon
    known[SPELL] = nil
    infos[14].isKnown = false
    Fire("SPELLS_CHANGED")
    Run()
    assert(not C.entries.b14 and not icon.entry, "fixture: the spell left the bar")
    assert(not Running(), "a cooldown of the icon that left still runs")
    Wait(11)
    known[SPELL], infos[14].isKnown = true, true
    Fire("SPELLS_CHANGED")
    Run()
    assert(C.entries.b14 and Seen("b14"))

    -- SPELL_UPDATE_CHARGES can extend or shorten a public running cooldown.
    Spells({ b11 = { hideCooling = true } })
    chargeState[101].isActive = true
    for _, length in ipairs({ 20, 4 }) do
        Cooldown(101, 12)
        assert(not Seen("b11"), "charged spell was visible while cooling")
        Wait(2)
        cdState[101] = { start = now, length = length }
        Fire("SPELL_UPDATE_CHARGES")
        Run()
        Wait(length == 20 and 11 or 6)
        assert(Seen("b11") == (length == 4), "stale wake after recharge changed to " .. length)
        Cooldown(101)
    end
    chargeState[101].isActive = false

    -- The first of two charges returns inside a global cooldown, in combat: counts and times are secret there
    -- and only a cooldown event says whether the global cooldown is all that runs.
    Spells({})
    Step(keys.hideNoCharges, true)
    chargeState[101].isActive = true
    Fight(true)
    Cooldown(101, 12)
    assert(not Seen("b11"), "an icon without charges stayed")
    Wait(11.5)
    Fire("SPELL_UPDATE_CHARGES")
    Run()
    assert(not Seen("b11"), "the icon came back without a charge")
    steady = { info = { isActive = true, isOnGCD = false, isEnabled = true, startTime = SECRET_NUM, duration = SECRET_NUM },
        duration = NewDuration(true, 0, 0), charges = { maxCharges = 2, isActive = true, currentCharges = SECRET_NUM } }
    Fire("SPELL_UPDATE_CHARGES")
    Run()
    Wait(1)
    assert(Seen("b11"), "the icon stays away although a charge is back")
    steady = nil
    chargeState[101].isActive = false
    Cooldown(101)
    Fight(false)
    Step(keys.hideNoCharges, false)

    -- The other rules that take an icon away (form, usable, spell alert, Maximum icons) hide a running cooldown,
    -- not its end: sound and pulse come when the spell is ready, once, and not when the icon comes back.
    local form, pulses, pulse = 0, 0, C.Pulse.Ready
    GetShapeshiftForm = function() return form end
    GetShapeshiftFormInfo = function() return 1, true, true, 5487 end
    C.Pulse.Ready = function() pulses = pulses + 1 end
    Step(keys.readyPulse, true)
    local function Shift(index)
        form = index
        Fire("UPDATE_SHAPESHIFT_FORM")
        Run()
    end
    local entry, rule
    local function Ends(label, hide, show)
        entry, sounds, pulses, alerts.b14 = C.entries.b14, 0, 0, nil
        Cooldown(SPELL, 20)
        Wait(5)
        hide()
        assert(not Seen("b14") and entry.cooling, label .. ": fixture")
        Wait(14)
        assert(sounds == 0 and pulses == 0, label .. ": ready early")
        Wait(2)
        assert(sounds == 1 and pulses == 1 and not entry.cooling, label .. ": the hidden spell's end was missed")
        Wait(10)
        show()
        Wait(2)
        assert(Seen("b14") and sounds == 1 and pulses == 1, label .. ": the end was reported again")
        -- Back on screen in time: the icon's own swipe takes over again.
        Cooldown(SPELL, 20)
        hide()
        Wait(5)
        show()
        assert(Seen("b14") and not entry.icon.waking, label .. ": the spare swipe runs beside the icon")
        Wait(16)
        assert(sounds == 2 and pulses == 2, label .. ": the shown icon did not end once")
        -- Cast while the icon is away.
        hide()
        Cooldown(SPELL, 20)
        Wait(21)
        assert(sounds == 3 and pulses == 3, label .. ": a cooldown that started hidden was missed")
        show()
    end
    for _, fight in ipairs({ false, true }) do
        local where = fight and " in combat" or ""
        Spells({ b14 = { formRule = 1, sound = "file:123" } })
        if fight then Fight(true) end
        Ends("form" .. where, function() Shift(1) end, function() Shift(0) end)
        if fight then Fight(false) end
        Spells({ b14 = { procOnly = true, sound = "file:123" } })
        entry = C.entries.b14
        rule = function(on) entry.procOn = on; C.Effects.Regate(entry); Run() end
        rule(true)
        if fight then Fight(true) end
        Ends("spell alert" .. where, function() rule(false) end, function() rule(true) end)
        if fight then Fight(false) end
    end
    Spells({ b14 = { sound = "file:123" } })
    Ends("Maximum icons", function() Step(keys.maxIcons, 1) end, function() Step(keys.maxIcons, 0) end)
    -- A used-up item has nothing to announce: its icon waits for the bags, not for its cooldown, and says so then.
    local texture = C_Item.GetItemIconByID
    C_Item.GetItemIconByID = function(item) return (item == 5512 or item == 777) and 538745 or texture(item) end
    Step("listsData", assert(Codec.EncodeLists({ v = 1, specs = { [C.state.specID] = { ess = { "b14", "i5512", "i777" } } } })))
    Step(keys.hideOutOfStock, true)
    Spells({ i5512 = { sound = "file:123" }, i777 = { sound = "file:123", formRule = 1 } })
    local function Bags(item, count, seconds)
        bagCounts[item], C_Item.cooldowns[item] = count, seconds and { now, seconds, true } or nil
        Fire("BAG_UPDATE_COOLDOWN")
        Fire("BAG_UPDATE_DELAYED")
        Run()
        Wait(1)
    end
    for _, item in ipairs({ 5512, 777 }) do
        local key = "i" .. item
        Bags(item, 2)
        sounds, pulses = 0, 0
        Bags(item, 0, 60)
        assert(not Seen(key) and C.entries[key].cooling, key .. ": fixture")
        Wait(70)
        assert(sounds == 0 and pulses == 0, key .. ": an item that is used up was announced as ready")
        Bags(item, 1)
        assert(Seen(key) and sounds == 1 and pulses == 1, key .. ": a restocked item is not ready")
        -- Used up while another rule hides it, then restocked: from there on its end counts.
        if item == 777 then
            Bags(item, 1, 60)
            Shift(1)
            Bags(item, 0, 60)
            assert(not Seen(key) and not C.entries[key].icon.waking, key .. ": the end of a used-up item is awaited")
            Bags(item, 1, 60)
            Wait(62)
            assert(sounds == 2 and pulses == 2, key .. ": the end of a hidden item in stock was missed")
            Shift(0)
        end
        Bags(item, 0)
    end
    C_Item.GetItemIconByID = texture
    Step("listsData", "")
    Step(keys.hideOutOfStock, false)
    -- Nothing waits for the end of a hidden icon without an alert.
    Step(keys.readyPulse, false)
    Spells({ b14 = { formRule = 1 } })
    Cooldown(SPELL, 20)
    Shift(1)
    assert(not Seen("b14") and not C.entries.b14.icon.waking, "a hidden icon without an alert runs a spare swipe")
    Shift(0)
    Cooldown(SPELL)
    C.Pulse.Ready = pulse

    -- A ready icon with the choice: a repeated event starts nothing.
    Spells({ b14 = { hideCooling = true } })
    Cooldown(SPELL)
    local frames, swipes = created.Cooldown, 0
    local function Swipes()
        local n = 0
        for i = 1, #all do n = n + (all[i].calls.swipe or 0) + (all[i].kind == "Cooldown" and all[i].calls.Clear or 0) end
        return n
    end
    swipes = Swipes()
    for _ = 1, 20 do Fire("SPELL_UPDATE_COOLDOWN", SPELL, SPELL) end
    Run()
    assert(created.Cooldown == frames and Swipes() == swipes, "a ready icon wrote to a swipe")
    NoOnUpdate()
    module:Disable()
    assert(not Running(), "a cooldown runs on after the module stopped")
end)() end
]=]

for _, client in ipairs({ { "Retail", 120200 }, { "Forever", 16002 } }) do
    for key in pairs(_G) do if globals[key] == nil then _G[key] = nil end end
    for key, value in pairs(globals) do _G[key] = value end
    HIDE_ON_COOLDOWN = { forever = client[1] == "Forever" }
    GetBuildInfo = function() return "", "", "", client[2] end
    support.Run("suite_cooldown_manager_contract.lua", CHECKS, "------------------------------------------------------------------ enable: capture")
    print(client[1] .. ": icons hidden by their cooldown come back at its end")
end
