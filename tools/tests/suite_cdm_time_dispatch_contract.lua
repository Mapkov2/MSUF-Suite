-- Exercise the indexed custom bar with both ready visuals disabled.
local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local event, list = "SPELL_UPDATE_COOLDOWN", {}
    local config = S.Config(ID)
    module.config, module.context, module.active = config, S.NewContext(ID), true
    module:Enable()
    Run()
    for _, slot in ipairs(Suite.CDM.SLOTS) do
        config[Suite.CDM.KEYS[slot.key].on] = slot.key == "c1"
    end
    for i = 1, 20 do
        local id = 20000 + i
        known[id], names[id] = true, "Ability " .. i
        if i <= 5 then chargeState[id] = { isActive = true } end
        list[i] = "s" .. id
    end
    config.listsData = assert(Codec.EncodeLists({ v = 1, specs = { [C.state.specID] = { c1 = list } } }))
    config.c1_bling, config.c1_readyPulse, config.c1_maxIcons = false, false, 0
    module:Refresh()
    Run()
    Run(5)
    assert(#C.Index.cooldown == 20 and #C.Index.charged == 5)
    assert(not C.views.c1.bling and not C.views.c1.readyPulse)

    steady = {
        info = { isActive = true, isOnGCD = false, isEnabled = true, startTime = now, duration = 12 },
        duration = NewDuration(false, now, 12),
        charges = { maxCharges = 2, isActive = true, currentCharges = 1 },
    }
    Fire(event, nil)
    Run()
    -- Count only the timing module, excluding fixture, routing and native stubs.
    local source = debug.getinfo(C.Time.Refresh, "S").source
    local function Cost(spell, budget)
        local instructions = 0
        local measure = _VERSION == "Lua 5.1" and not jit and not debug.gethook()
        if measure then
            debug.sethook(function()
                if debug.getinfo(2, "S").source == source then instructions = instructions + 1 end
            end, "", 1)
        end
        Fire(event, spell)
        if measure then
            debug.sethook()
            assert(instructions > 0 and instructions <= budget, "Time.lua disabled ready visuals cost " .. instructions)
        end
    end
    -- Budgets measured on the same fixtures immediately before Ready Pulse.
    local spells, charges = cdCalls, cdSpells.charges
    Cost(nil, 4195)
    assert(cdCalls - spells == 20 and cdSpells.charges - charges == 5)
    -- One active charge spell used 248 instructions before the recharge text fix.
    Cost(20001, 248)
    config.c1_stackText, config.c1_desat = false, false
    module:Refresh()
    Run()
    steady.info.isActive, steady.charges.isActive = false, false
    Fire(event, 20001)
    Run()
    local charged = C.Index.bySpell[20001][1]
    assert(not charged.icon.stackOn and not charged.icon.desatCurve and not charged.cooling)
    charges = cdSpells.charges
    Cost(20001, 188)
    assert(cdSpells.charges == charges + 1)
    steady = nil

    -- A ready -> cooling -> ready transition can occur before the next layout.
    local entry = C.Index.bySpell[20020][1]
    entry.ov = { usedSound = true, hideReady = true, showGCD = false }
    combat = true
    C.Index.Rebuild()
    C.Time.Refresh(entry, "full")
    Run()
    assert(entry.cooling == false and entry.hidden)
    local used, layouts = 0, 0
    local onUse, apply = C.Alerts.Used, C.Layout.Apply
    C.Alerts.Used = function(e)
        if e == entry then used = used + 1 end
    end
    C.Layout.Apply = function(slot, ...)
        if slot == entry.slot then layouts = layouts + 1 end
        return apply(slot, ...)
    end
    cdState[20020] = { start = now, length = 8 }
    assert(Fire(event, nil) and entry.cooling and not entry.hidden)
    cdState[20020] = nil
    assert(Fire(event, nil) and not entry.cooling and entry.hidden)
    assert(used == 1 and layouts == 0, "global events must observe both edges synchronously")
    Run()
    C.Alerts.Used, C.Layout.Apply = onUse, apply
    assert(layouts == 1, "same-frame layout requests must merge")
    assert(#dispatch.errors == 0, dispatch.errors[1])
end)() end
]=], "------------------------------------------------------------------ enable: capture")
