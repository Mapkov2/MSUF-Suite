-- Use the real Suite controller, event subscriptions, codec and sound layer.
local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local function Step(key, value)
        config[key] = value
        module:Refresh()
        Run()
    end
    local show, hide = "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"
    local change, icon = "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", "SPELL_UPDATE_ICON"
    local kit, base, replacement = "kit:353421", 104, 1269383
    local current, reads, sounds = base, 0, {}
    C_Spell.GetOverrideSpell = function(id)
        assert(id == base, "queried an unrelated spell")
        reads = reads + 1
        return current
    end
    PlaySoundFile = function(file, channel)
        assert(channel == "Master")
        sounds[#sounds + 1] = file
        return true
    end
    local function Choices(fields)
        Step("spellsData", assert(Codec.EncodeSpells({e={b14=fields}})))
    end
    local function Change(id)
        current = id or base
        assert(Fire(change, base, id))
    end
    Run(3)
    Step("ess_procGlow", false)
    Step("uti_procGlow", false)
    Step("ext_procGlow", false)
    Choices({})
    assert(not Registered(show) and not Registered(hide), "no visual listener in this fixture")
    Fire(icon, base)
    assert(reads == 0 and #sounds == 0, "opt-in only")
    local fields = {procSound="file:123", overrideSound=kit, overrideSoundSpell=replacement}
    Choices(fields)
    assert(e14.ov.procSound == "file:123" and e14.ov.overrideSound == kit
        and e14.ov.overrideSoundSpell == replacement, "spell sounds lost in profile round trip")
    assert(Registered(show) and Registered(hide), "sound alone must subscribe to both glow events")
    assert(e14.cooldownRules.procGlow == false and #sounds == 0, "setting a sound changed glow or played a sample")
    Fire(show, SECRET_NUM)
    Fire(show, base)
    Run(2)
    Fire(show, base)
    assert(#sounds == 1 and sounds[1] == 123, "one sound per glow even after a delay")
    Fire(hide, base)
    Fire(show, base)
    Fire(hide, base)
    assert(#sounds == 2, "glow rearmed")
    C.state.muteSounds = true
    Fire(show, base)
    Change(replacement)
    C.state.muteSounds = false
    Fire(show, base)
    Change(replacement)
    Fire(hide, base)
    Change(nil)
    assert(#sounds == 2, "muted state was replayed")
    Change(1040)
    assert(#sounds == 2, "filter was ignored")
    Change(replacement)
    Fire(change, base, SECRET_NUM)
    Fire(change, SECRET_NUM, replacement)
    Fire(icon, base)
    Run(3)
    Change(replacement)
    assert(#sounds == 3 and sounds[3] == 7962262, "override and icon updates doubled the sword sound")
    Change(nil)
    current = replacement
    Fire(icon, 101)
    assert(#sounds == 3, "unrelated icon")
    Fire(icon, base)
    C.Index.Rebuild()
    Fire(icon)
    Change(replacement)
    assert(#sounds == 4, "icon fallback followed by the primary event")
    current = SECRET_NUM
    Fire(icon)
    current = replacement
    Fire(icon)
    assert(#sounds == 4, "secret override rearmed the sound")
    current = base
    Fire(icon)
    Change(replacement)
    assert(#sounds == 5, "a fallback-only end must rearm the same override")
    Change(nil)
    Run()
    Choices({overrideSound="file:777"})
    assert(not Registered(show) and not Registered(hide), "removed proc sound kept glow events")
    Change(1040)
    Change(replacement)
    Change(base)
    Change(nil)
    assert(#sounds == 7 and sounds[6] == 777 and sounds[7] == 777, "any replacement, never the base")
    C.state.soundQuietUntil = now + 2
    Change(replacement)
    Run(3)
    Change(replacement)
    assert(#sounds == 7, "loading screen replayed an existing replacement")
    Choices({})
    overlayed[replacement] = true
    Choices(fields)
    Fire(show, replacement)
    Change(replacement)
    assert(#sounds == 7, "enabling a sound during an existing proc")
    Change(nil)
    Fire(hide, base)
    overlayed[replacement] = nil
    Run()
    -- One spell can reach the same selection from a Blizzard slot and a
    -- second, custom slot. Both still receive the visual updates.
    local copy = {src="s", key="s104", slot="uti", base=base, spell=base, family=1, linked={}, ov=fields}
    local extra = C.plans.uti.entries
    extra[#extra+1] = copy
    C.Index.Rebuild()
    Fire(show, base)
    assert(e14.procOn and copy.procOn and #sounds == 8, "one glow sound across bars")
    Fire(hide, base)
    Change(replacement)
    assert(#sounds == 9 and copy.spell == replacement, "one replacement sound across bars")
    Change(nil)
    extra[#extra] = nil
    Run()
    Choices({procSound=kit, overrideSound=kit})
    Run(1)
    Change(replacement)
    Fire(show, replacement)
    assert(#sounds == 10, "same sound for both signals in one frame")
    Fire(hide, replacement)
    Change(nil)
    Run(1)
    C.state.preview = true
    Change(replacement)
    Fire(show, replacement)
    C.state.preview = false
    Fire(hide, replacement)
    Change(nil)
    assert(#sounds == 10, "preview must stay quiet")
    Choices({})
    local before = reads
    Fire(icon)
    Change(replacement)
    assert(before == reads and #sounds == 10, "disabled rules must be inert")
    -- Original Arms use case on an explicitly added spell in combat. The
    -- fixture's active specialization is a mage, with no Warrior code paths.
    base, current = 1464, 1464
    known[base], names[base], names[replacement] = true, "Slam", "Heroic Strike"
    config.listsData = assert(Codec.EncodeLists({specs={[63]={c1={"s1464"}}}}))
    config.c1_on = true
    Step("spellsData", assert(Codec.EncodeSpells({e={s1464=fields}})))
    assert(C.entries.s1464 and C.entries.s1464.icon, "custom spell did not bind")
    combat = true
    Fire("PLAYER_REGEN_DISABLED")
    Run()
    ResetCalls()
    Change(replacement)
    Run()
    Fire(icon, base)
    Change(replacement)
    assert(C.entries.s1464.spell == replacement and #sounds == 11 and sounds[11] == 7962262,
        "Slam should play one sword sound upon becoming Heroic Strike")
    Change(nil)
    Run()
    assert(Calls("index") == 0 and #sounds == 11, "combat reset must be silent and avoid reindexing")
    Change(replacement)
    assert(#sounds == 12, "second Heroic Strike")
    combat = false
    Fire("PLAYER_REGEN_ENABLED")
    Run()
    assert(#sounds == 12, "combat exit replay")
    print("suite_cdm_spell_sounds_contract: OK")
end)() end
]=], "------------------------------------------------------------------ MSUF anchor notifications")
