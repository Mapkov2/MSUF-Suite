-- Reuse the actual visible menu, registry, client and preview kit from the true-preview fixture.
BH3("S04-A2", function()
    local nav = P.NameplatesNav
    assert(P.SetMany(ID, { enemyNpcAuraMode = 2 }))
    local actual, reveal = {}, nav.Reveal
    nav.Reveal = function(key, ...)
        local shown = reveal(key, ...)
        if shown then actual[#actual + 1] = key end
        return shown
    end
    for _, case in ipairs({
        { "Auras", "enemyNpcDebuffs" }, { "Buffs", "enemyNpcBuffs" },
        { "ControlAura", "enemyNpcControl" }, { "SoftTarget", "softTargetEnemy", 2 },
    }) do
        assert(P.SetMany(ID, { [case[2]] = case[3] or true }))
        if case[1] == "SoftTarget" then preview:SampleHighlight("soft") end
        preview:Paint()
        local handle = assert(preview.kit.entries["enemy." .. case[1]]).region
        assert(handle:IsVisible(), case[1] .. " has no visible hit target")
        handle:GetScript("OnClick")(handle, "RightButton")
        assert(actual[#actual] == case[2], case[1] .. " opened " .. tostring(actual[#actual]))
        local part = assert(P.NameplatesRegistry.PartOf(case[2]))
        assert(select(2, nav.Current()) == part.key, "the inspector opened the wrong part")
    end
    nav.Reveal = reveal
end)
BH3("S04-A3", function()
    local nav = P.NameplatesNav
    P.NameplatesWorkspace.Select(P.NameplatesWorkspace.ui, "friendly")
    assert(P.SetMany(ID, { friendlyCastTimeEnabled = false }))
    local actual, reveal = nil, nav.Reveal
    nav.Reveal = function(key, ...)
        actual = key
        return reveal(key, ...)
    end
    P.NameplatesEditorLayers.Focus(preview, "castbar", "castTime")
    local scope, part = nav.Current()
    assert(actual == "friendlyCastTimeEnabled" and scope == "friendly"
        and part == P.NameplatesRegistry.PartOf(actual).key, "the friendly cast-time layer opened another setting")
    nav.Reveal = reveal
    -- A failed exact jump preserves the local friendly part and its scope.
    assert(not P.OpenNameplateSetting("unknownNameplateControl"))
    assert(scope == nav.Current() and part == select(2, nav.Current()), "a failed jump lost the current local part")
end)
