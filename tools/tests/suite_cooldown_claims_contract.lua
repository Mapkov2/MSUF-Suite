-- Ownership checks against the actual CDM data plane.
local root = assert(arg[1])
local W = dofile(root .. "/tools/tests/cdm_data_world.lua")(root)
local C, CDM = W.C, W.NS.CDM
local failures = 0
local function Case(name, body)
    local ok, why = pcall(body)
    print((ok and "PASS " or "FAIL ") .. name .. (ok and "" or ": " .. tostring(why)))
    if not ok then failures = failures + 1 end
end
local function Seed()
    W.Views()
    C.views.def.on, C.views.ext.on, C.views.buf.on, C.views.bar.on = false, false, false, false
    C.views.c1.on, C.views.c1.shareContents = true, true
    C.views.c2.on, C.views.c2.shareContents = true, true
    C.state.specID, C.state.raidEssentials = 63, false
    W.infos[81] = { cooldownID=81, spellID=196718, category=1, isKnown=true, flags=0, linkedSpellIDs={}, charges=false }
    W.infos[82] = { cooldownID=82, spellID=198589, category=1, isKnown=true, flags=0, linkedSpellIDs={}, charges=true }
    W.sets[0], W.sets[1] = {}, {81,82}
    W.known[196718], W.known[198589] = true, true
    C_Spell.GetBaseSpell = function(id) return id end
    C_SpellBook.FindSpellOverrideByID = function() end
    C.lists = CDM.CleanLists({shared={c1={"s196718","s198589"}}})
    C.spells = CDM.CleanSpells({e={s196718={timeText=3,barText="Authored choice"}}})
    C.Resolve.SpellsChanged()
    C.Catalog.Rebuild()
end
local function Build()
    C.Resolve.Build()
end
local function CountSpell(id)
    local count = 0
    for slot, plan in pairs(C.plans) do
        if C.views[slot].on then
            for _, entry in ipairs(plan.entries) do if entry.spell == id then count = count + 1 end end
        end
    end
    return count
end
Case("shared s row claims Blizzard identities while preserving s choices", function()
    Seed(); Build()
    assert(CountSpell(196718)==1 and CountSpell(198589)==1, "duplicated native entries")
    local row=C.plans.c1.entries
    assert(row[1].key=="s196718" and row[2].key=="s198589", "authored spell keys remapped")
    assert(row[1].ov.timeText==3 and row[1].ov.barText=="Authored choice", "authored s choices lost")
end)
Case("ordinary same-row s then b and b then s retain both authored entries", function()
    for _, list in ipairs({{"s196718","b81"},{"b81","s196718"}}) do
        Seed(); C.views.c1.shareContents=false; C.lists=CDM.CleanLists({specs={[63]={c1=list}}}); Build()
        assert(#C.plans.c1.entries==2 and C.plans.c1.entries[1].key==list[1]
            and C.plans.c1.entries[2].key==list[2], "ordinary explicit aliases removed or reordered")
    end
end)
Case("shared first owner precedes second shared row and explicit builtin list", function()
    Seed()
    C.lists=CDM.CleanLists({specs={[63]={uti={"b81","b82"}}},shared={c1={"s196718"},c2={"s196718","s198589"}}})
    Build()
    assert(#C.plans.c1.entries==1 and C.plans.c1.entries[1].spell==196718, "first owner lost Darkness")
    assert(#C.plans.c2.entries==1 and C.plans.c2.entries[1].spell==198589, "second row stole Darkness")
    assert(#C.plans.uti.entries==0, "builtin explicit list bypassed shared claims")
end)
Case("ordinary separate bars retain independently authored aliases", function()
    Seed(); C.views.c1.shareContents, C.views.c2.shareContents=false,false
    C.lists=CDM.CleanLists({specs={[63]={ess={"b81"},c1={"s196718","s198589"}}}})
    Build()
    assert(C.plans.ess.entries[1].key=="b81", "first explicit owner changed")
    assert(#C.plans.c1.entries==2 and C.plans.c1.entries[1].spell==196718
        and C.plans.c1.entries[2].spell==198589, "independent s entry was removed")
end)
Case("shared identity does not collapse unrelated ordinary aliases", function()
    Seed(); C.views.c2.shareContents=false
    C.lists=CDM.CleanLists({shared={c1={"s196718"}},specs={[63]={c2={"s198589","b82"}}}})
    Build()
    assert(CountSpell(196718)==1, "shared identity failed to take ownership")
    assert(CountSpell(198589)==2, "shared claims leaked to unrelated spell")
end)
Case("adding and removing shared identity restores ordinary aliases", function()
    Seed(); C.views.c2.shareContents=false
    C.lists=CDM.CleanLists({specs={[63]={c2={"s196718","b81"}}}})
    Build()
    assert(#C.plans.c2.entries==2, "ordinary setup lost aliases")
    C.lists.shared.c1={"s196718"}; Build()
    assert(#C.plans.c2.entries==0 and #C.plans.c1.entries==1, "shared identity failed to take ownership")
    C.lists.shared.c1={}; Build()
    assert(#C.plans.c2.entries==2 and #C.plans.c1.entries==0, "shared identity leaked after removal")
end)
Case("changing shared cooldown row to aura kind releases native identity", function()
    Seed(); Build()
    C.views.c1.kind=CDM.KIND.AURA_ICON; Build()
    assert(#C.plans.c1.entries==0, "cooldown keys entered aura row")
    assert(#C.plans.uti.entries==2, "native identity still held after kind change")
end)
Case("override and base aliases have one owner", function()
    Seed()
    W.infos[81].overrideSpellID=296718
    W.infos[81].linkedSpellIDs={396718}
    W.known[296718],W.known[396718]=true,true
    C_Spell.GetBaseSpell=function(id) if id==296718 or id==396718 then return 196718 end return id end
    C_SpellBook.FindSpellOverrideByID=function(id) if id==196718 then return 296718 end end
    C.lists=CDM.CleanLists({shared={c1={"s396718","s296718","s196718","b81"}}})
    C.Catalog.Rebuild(); Build()
    assert(#C.plans.c1.entries==1 and C.plans.c1.entries[1].key=="s396718", "override aliases duplicated")
    assert(CountSpell(296718)==1, "override remained in native utility")
end)
Case("no native catalog still preserves authored order", function()
    Seed(); W.sets[1]={}; C.Catalog.Rebuild(); Build()
    assert(#C.plans.c1.entries==2 and C.plans.c1.entries[1].key=="s196718" and C.plans.c1.entries[2].key=="s198589")
end)
Case("non-DH unknown spells never materialize", function()
    Seed(); W.known[196718],W.known[198589]=nil,nil
    W.infos[81].isKnown,W.infos[82].isKnown=false,false
    C.Catalog.Rebuild(); C.Resolve.SpellsChanged(); Build()
    assert(#C.plans.c1.entries==0, "unknown spells materialized")
end)
-- Blizzard lists Vanish twice for Subtlety: b31509 (Utility) and b54263 (Essential). The other specializations' records
-- come and go around the two, so their place in the catalog's table moves.
local VANISH, SPECS = 1856, { [259] = 1, [260] = 2, [261] = 3 }
local function Rogue(spec, others, blizzard)
    W.classID, W.specIndex, C.state.specID, C.state.raidEssentials = 4, SPECS[spec], spec, not blizzard
    W.infos, W.known, W.sets[0], W.sets[1] = {}, { [VANISH] = true }, {}, {}
    local function Record(id, spell, category)
        W.infos[id] = { cooldownID=id, spellID=spell, category=category, isKnown=true, flags=0, linkedSpellIDs={}, charges=false }
        table.insert(W.sets[category], id)
    end
    for i = 1, others do Record((spec * 7919 + i * i * 389) % 30000 + 100, 900000 + spec * 1000 + i, i % 2) end
    if spec == 261 then
        Record(31509, VANISH, 1)
        Record(54263, VANISH, 0)
    end
    C.Resolve.SpellsChanged(); C.Catalog.Rebuild(); Build()
end
local function Vanish()
    local places = {}
    for _, def in ipairs(CDM.SLOTS) do
        for _, entry in ipairs(C.plans[def.key] and C.plans[def.key].entries or {}) do
            if entry.spell == VANISH then places[#places + 1] = def.key .. ":" .. entry.key .. (entry.ov.readyGlow and "+glow" or "") end
        end
    end
    return table.concat(places, " ")
end
local function Fresh(lists, spells)
    W.Views()
    C.lists, C.spells = CDM.CleanLists(lists), CDM.CleanSpells(spells)
end
Case("a spell Blizzard lists twice keeps one entry across specializations", function()
    for others = 20, 80, 4 do
        Fresh()
        Rogue(261, others)
        local home = Vanish()
        assert(home == "ess:b31509", others .. ": two records of Vanish made " .. home)
        C.spells = CDM.CleanSpells({ e={ b31509={ readyGlow=true } } })
        for _, spec in ipairs({ 259, 260, 261, 260, 259, 261 }) do
            Rogue(spec, others)
            if spec == 261 then assert(Vanish() == "ess:b31509+glow", others .. ": a respec made it " .. Vanish()) end
        end
        C.lists = CDM.CleanLists({ hidden={ [261]={ b31509=true } } })
        Rogue(259, others); Rogue(260, others); Rogue(261, others)
        assert(Vanish() == "", others .. ": a respec brought a removed spell back as " .. Vanish())
    end
end)
Case("saved data names the record of a spell Blizzard lists twice", function()
    Fresh(nil, { e={ b54263={ readyGlow=true } } }); Rogue(261, 40)
    assert(Vanish() == "ess:b54263+glow", "a saved choice was left behind: " .. Vanish())
    C.lists = CDM.CleanLists({ hidden={ [261]={ b54263=true } } }); Build()
    assert(Vanish() == "", "a saved removal was left behind: " .. Vanish())
    for _, key in ipairs({ "b31509", "b54263" }) do
        Fresh({ specs={ [261]={ c1={ key } } } }); C.views.c1.on = true; Rogue(261, 40)
        assert(Vanish() == "c1:" .. key, "a bar's own Vanish came back on another bar: " .. Vanish())
        C.lists = CDM.CleanLists({ specs={ [261]={ ess={ key, inherit=true } } } }); Build()
        assert(Vanish() == "ess:" .. key, "an added Vanish stands beside the default one: " .. Vanish())
    end
    -- Two listed ones are the player's choice, as for a spell and its record.
    Fresh({ specs={ [261]={ ess={ "b54263" }, uti={ "b31509" } } } }); Rogue(261, 40)
    assert(Vanish() == "ess:b54263 uti:b31509", "a listed entry was removed: " .. Vanish())
end)
Case("without the spec defaults Blizzard's rows keep both records of a spell", function()
    for bar, list in ipairs({ { uti={ "b31509", "s133" } }, { ess={ "s133", "b54263" } }, { c1={ "s133" } } }) do
        Fresh(); C.views.c1.on = true; W.known[133] = true; Rogue(261, 40, true)
        assert(Vanish() == "ess:b54263 uti:b31509", "Blizzard's layout is not shown as it is: " .. Vanish())
        C.lists = CDM.CleanLists({ specs={ [261]=list } }); Build()
        assert(Vanish() == "ess:b54263 uti:b31509", "edit " .. bar .. " of one bar changed another: " .. Vanish())
    end
    Fresh({ specs={ [261]={ c1={ "b54263" } } } }); C.views.c1.on = true; Rogue(261, 40, true)
    assert(Vanish() == "uti:b31509 c1:b54263", "a moved record took the other one along: " .. Vanish())
    -- The Suite's Defensives row is a default in both modes: what it holds stands nowhere else.
    local defensives = C.Presets.DEFENSIVES[4]
    C.Presets.DEFENSIVES[4] = { VANISH }
    Fresh(); Rogue(261, 40, true)
    local held = Vanish()
    C.lists = CDM.CleanLists({ specs={ [261]={ uti={ "b31509" } } } }); Build()
    local listed = Vanish()
    C.Presets.DEFENSIVES[4] = defensives
    assert(held == "def:b31509", "a default stands beside Blizzard's record: " .. held)
    assert(listed == "ess:b54263 uti:b31509", "a listed record did not leave the default row: " .. listed)
end)
assert(failures==0, tostring(failures) .. " ownership scenarios failed")
