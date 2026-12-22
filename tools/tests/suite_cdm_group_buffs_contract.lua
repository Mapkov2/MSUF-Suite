local root = assert(arg[1])
local W = dofile(root .. "/tools/tests/cdm_data_world.lua")(root)
local C, CDM = W.C, W.NS.CDM
W.NS.Client.isForever = arg[2] == "Forever"
W.Views()
W.sets[4] = { 198715, 198716 }
W.infos[198715] = { spellID = 33763, category = 4, isKnown = true, hasAura = true }
W.infos[198716] = { spellID = 774, category = 4, isKnown = true, hasAura = true, flags = 2 }
assert(C.Catalog.Ready(), "group buffs alone must establish native data readiness")
C.Catalog.Rebuild()
local rec = assert(C.Catalog.records[198715], "Lifebloom was dropped from the GroupBuff source")
assert(rec.groupAura and rec.family == 2 and rec.bar == "buf", "group buff must enter the buff catalog")
assert(C.Catalog.records[198716].groupAura and not C.Catalog.records[198716].bar,
    "hidden group buff lost its identity or became visible by default")
C.Resolve.Build()
assert(C.entries.b198715 and C.entries.b198715.unit == "group" and C.entries.b198715.auraHelpful,
    "automatic Lifebloom must follow group recipients")
assert(C.plans.buf.hasRecipients, "resolved group entries must enable the recipient consumer")
C.spells = CDM.CleanSpells({ e = { b198715 = { auraUnit = 5 } } })
C.Resolve.Build()
C.Index.Rebuild()
local harmful = C_Spell.IsSpellHarmful
C_Spell.IsSpellHarmful = function(id) return id == 900123 end
C.Catalog.OnOverride(33763, 900123)
assert(C.entries.b198715.unit == "target" and not C.plans.buf.hasRecipients,
    "direct harmful override retained the group consumer")
C.Catalog.OnOverride(33763, nil)
assert(C.entries.b198715.unit == "group" and C.plans.buf.hasRecipients,
    "direct override back to Lifebloom failed to restore group tracking")
C_Spell.IsSpellHarmful = harmful
for choice, unit in pairs({ [2] = "player", [3] = "target", [4] = "both", [5] = "group" }) do
    C.spells = CDM.CleanSpells({ e = { b198715 = { auraUnit = choice } } })
    C.Resolve.Build()
    assert(C.entries.b198715.unit == unit, "explicit tracking choice lost precedence")
end
C_Spell.IsSpellHarmful = function(id) return id == 589 end
C.spells = CDM.CleanSpells({ e = { a33763 = { auraUnit = 5 }, d589 = { auraUnit = 5 } } })
C.lists = CDM.CleanLists({ specs = { [63] = { buf = { "a33763", "b198716", "d589", "a102342", "g102342" } } } })
C.state.specID = 63
C.Resolve.Build()
assert(C.entries.a33763.unit == "group" and C.entries.b198716.unit == "group",
    "custom or manually selected hidden buffs cannot track the group")
assert(C.entries.d589.unit == "target", "the buff-only Group choice must preserve a harmful aura's target route")
assert(C.entries.a102342.unit == "player" and C.entries.g102342.unit == "group" and C.entries.g102342.auraHelpful,
    "own external defensive must not replace the received aura of the same spell")
local replacement = { family = 1, src = "s" }
assert(C.EntryFill.ApplyReplacement(replacement, { replaceAura = 589, auraUnit = 5 }) and replacement.unit == "target",
    "a harmful replacement aura disappeared through the Group buff choice")
C_Spell.IsSpellHarmful = harmful
W.combat = true
W.infos[198715].selfAura = true
W.sets[4][3] = 198719
W.infos[198719] = { spellID = 139, category = 4, isKnown = true, hasAura = true }
for _ = 1, 30 do if C.Catalog.Rebuild(true) then break end end
assert(C.Catalog.records[198715].groupAura, "combat catalog lost the source category")
assert(C.Catalog.records[198719].groupAura, "a new combat-sliced group record lost its source identity")

-- Reuse the hostile native-container fixture, including its sealed buttons.
-- These cases exercise the actual Auras/Containers/Recipients integration.
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_auras_contract.lua", [=[
do (function()
    NS.Client.isForever = arg[2] == "Forever"
    local recipients, driver, reads = {}, nil, 0
    local function SensorFire(sensor, event)
        local callback = R[sensor].scripts[event]
        if callback then callback(sensor) end
    end
    local present = { player = true, party1 = true, party2 = true, target = true }
    local restricted, opaque = false, false
    Enum.SecrecyLevel = { NeverSecret = 0 }
    C_Secrets.GetSpellAuraSecrecy = function() return restricted and 1 or 0 end
    rawset(_G, "UnitExists", function(unit) return present[unit] == true end)
    C.Catalog = C.Catalog or {}
    C.Catalog.SpellName = function(id) return tostring(id) end
    C_UnitAuras.GetAuraDataBySpellName = function(unit, name, filter)
        assert(not restricted, "restricted identity reached a RequiresNonSecretAura query")
        assert(filter:find("HELPFUL|PLAYER", 1, true), "recipient search must exclude another druid's buff")
        -- Model the live report: this hidden tracking aura is absent from
        -- ordinary player/group scans, but native Target already included it.
        if not filter:find("INCLUDE_NAME_PLATE_ONLY", 1, true) then return nil end
        reads = reads + 1
        if opaque then return Secret() end
        if recipients[unit] then return { spellId = tonumber(name) } end
    end
    local create = S.CreateFrame
    S.CreateFrame = function(kind, name, parent, template)
        if kind ~= "Frame" or parent or template then return create(kind, name, parent, template) end
        driver = { events = {} }
        function driver:SetScript(_, callback) self.callback = callback end
        function driver:RegisterEvent(event) self.events[event] = true end
        function driver:UnregisterAllEvents() for event in pairs(self.events) do self.events[event] = nil end end
        return driver
    end
    local public, publicChecks, dispatches = S.Public, 0, 0
    S.Public = function(value)
        publicChecks = publicChecks + 1
        return public(value)
    end
    S.Dispatch = function(callback, ...)
        dispatches = dispatches + 1
        return callback(...)
    end
    LoadRuntime("AuraRecipients.lua")
    S.Public = public
    local function Fire(event, unit)
        if driver and driver.events[event] then driver.callback(driver, event, unit) end
    end
    local function Current()
        return assert(C.AuraContainers.live.c6.aura["group:b198715"], "no group aura container")
    end
    local view = View("c6", 2)
    view.keepSlots, view.showMissing = true, true
    C.views.c6 = view
    local entry = Aura("c6", "b198715", "b", "group", Set(33763),
        { auraHelpful = true, ov = { sound = "file:54321", lossSound = "file:54322" } })
    C.entries[entry.key] = entry
    Plan("c6", 2, { entry })
    recipients.party1 = true
    A.Sync("c6")
    RunTimers()
    local rec = Current()
    assert(rec.unit == "party1" and R[rec.frame].unit == "party1", "off-target Lifebloom was not bound")
    assert(R[rec.frame].slots.s1.filter == "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY",
        "group native slot omitted hidden tracking auras")
    local container = rec.frame
    -- Group sounds use the actual caster-filtered button, never unit='group'
    -- in a native sound registration. Model native hide/show after SetUnit;
    -- the production selection and hush decision remain under test.
    C.state.soundQuietUntil, C.state.muteSounds = 0, false
    C.Alerts.SyncAuraSounds()
    local button = Acquired(container, "s1")
    local sensors = {}
    for region, state in pairs(R) do
        if state.parent == button and state.scripts then sensors[#sensors + 1] = region end
    end
    assert(#sensors == 1, "file sounds on a group buff need one native-button sensor")
    local sensor, nativeActive = sensors[1], true
    local setUnit = ContainerMethods.SetUnit
    ContainerMethods.SetUnit = function(frame, unit)
        setUnit(frame, unit)
        if frame == container then
            if nativeActive then SensorFire(sensor, "OnHide") end
            nativeActive = recipients[unit] == true
            if nativeActive then SensorFire(sensor, "OnShow") end
        end
    end
    NOW = NOW + 5
    local sounds = played.files
    recipients.party1 = nil
    Fire("UNIT_AURA", "party1")
    RunTimers()
    assert(played.files == sounds + 1 and played.file == 54322, "last group buff loss was muted by a recipient transfer")
    NOW = NOW + 5
    recipients.party1 = true
    Fire("UNIT_AURA", "party1")
    RunTimers()
    assert(played.files == sounds + 2 and played.file == 54321, "first group buff gain was muted by a recipient transfer")
    ContainerMethods.SetUnit = setUnit
    local before = reads
    COMBAT, ACCESS, AURAS_SECRET = true, false, true
    publicChecks, dispatches = 0, 0
    for _ = 1, 100 do Fire("UNIT_AURA", "party1") end
    Fire("UNIT_AURA", Secret())
    Fire("UNIT_AURA", "nameplate1")
    assert(publicChecks == 102, "recipient events must check unit readability once")
    assert(dispatches == 100, "secret or untracked units reached the recipient dispatch")
    RunTimers()
    assert(reads == before + 1 and Current().frame == container, "burst must read one changed unit and reuse its sealed slot")
    Fire("PLAYER_TARGET_CHANGED")
    RunTimers()
    assert(Current().unit == "party1", "retargeting discarded the group recipient")
    -- Retargeting or refocusing between two buffed non-party allies keeps the token
    -- and must refresh the native container once without firing on ordinary UNIT_AURA.
    do
        recipients.party1, recipients.target, present.target = nil, true, true
        Fire("UNIT_AURA", "party1")
        Fire("UNIT_AURA", "target")
        RunTimers()
        local rec = Current()
        assert(rec.unit == "target", "target should become the recipient when no party member has the buff")
        local beforeUpdates = R[rec.frame].updates or 0
        Fire("PLAYER_TARGET_CHANGED")
        RunTimers()
        assert((R[rec.frame].updates or 0) == beforeUpdates + 1,
            "same-token retarget between two buffed allies did not refresh the native aura container")
        Fire("UNIT_AURA", "target")
        RunTimers()
        assert((R[rec.frame].updates or 0) == beforeUpdates + 1,
            "ordinary UNIT_AURA must not trigger an extra UpdateAllAuras refresh")
        recipients.target, recipients.focus, present.focus = nil, true, true
        Fire("UNIT_AURA", "target")
        Fire("UNIT_AURA", "focus")
        RunTimers()
        assert(rec.unit == "focus", "focus should become the recipient when target loses the buff")
        beforeUpdates = R[rec.frame].updates or 0
        Fire("PLAYER_FOCUS_CHANGED")
        RunTimers()
        assert((R[rec.frame].updates or 0) == beforeUpdates + 1,
            "same-token refocus between two buffed allies did not refresh the native aura container")
        recipients.focus, recipients.party1 = nil, true
        Fire("UNIT_AURA", "focus")
        Fire("UNIT_AURA", "party1")
        RunTimers()
        assert(rec.unit == "party1", "party1 restored as recipient after target/focus check")
    end
    recipients.party1, recipients.party2 = nil, true
    Fire("UNIT_AURA", "party1")
    Fire("UNIT_AURA", "party2")
    RunTimers()
    assert(Current().unit == "party2" and Current().frame == container, "combat recipient transfer rebuilt the container")
    opaque = true
    Fire("UNIT_AURA", "party2")
    RunTimers()
    assert(Current().unit == "party2", "opaque aura result selected another recipient")
    opaque, restricted = false, true
    before = reads
    Fire("ADDON_RESTRICTION_STATE_CHANGED")
    RunTimers()
    assert(reads == before, "restricted spells must never be queried")
    restricted = false
    recipients.party2, recipients.raid7, present.raid7 = nil, true, true
    Fire("GROUP_ROSTER_UPDATE")
    RunTimers()
    assert(Current().unit == "raid7", "raid roster did not transfer the recipient")
    recipients.raid7 = nil
    Fire("GROUP_ROSTER_UPDATE")
    RunTimers()
    assert(Current().unit == "player", "reassigned roster token retained a stale recipient")
    -- One visible consumer must not prevent another one from reseeding when
    -- it returns after missing aura changes while hidden.
    local second = Aura("c5", "a33763", "a", "group", Set(33763), { auraHelpful = true })
    C.views.c5 = View("c5", 2)
    C.views.c5.keepSlots, C.views.c5.maxIcons = true, 1
    Plan("c5", 2, { Aura("c5", "a777", "a", "player", Set(777)), second })
    COMBAT, ACCESS, AURAS_SECRET = false, true, false
    A.Sync("c5")
    local customRec = assert(C.AuraContainers.live.c5.aura["group:a33763"], "recipient beyond the old icon limit lost its slot")
    assert(R[customRec.frame].slots.s1.filter == "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY",
        "a custom Group slot must keep the player's caster filter and hidden tracking auras")
    A.SetBarMouse("c6", false)
    recipients.party1 = true
    Fire("UNIT_AURA", "party1")
    RunTimers()
    A.SetBarMouse("c6", true)
    RunTimers()
    assert(Current().unit == "party1", "a returning consumer was not refreshed while another kept the driver running")
    A.Release("c5")
    -- The outgoing defensive is shown by Blizzard's aura button, with the
    -- public recipient on its own name region.
    rawset(_G, "UnitName", function(unit) return unit == "party1" and "Ally" or Secret() end)
    S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value or nil end
    local externalSecret = false
    C_Secrets.ShouldSpellAuraBeSecret = function(id) return id == 102342 and externalSecret end
    local external = Aura("c5", "g102342", "g", "group", Set(102342), { auraHelpful = true, name = "Ironbark" })
    C.views.c5 = View("c5", 3)
    C.views.c5.barStacks, C.views.c5.barStackMax = true, 8
    C.views.c5.barStackColorAt, C.views.c5.barStackColor = 4, "ff6633"
    Plan("c5", 3, { external })
    A.Sync("c5")
    RunTimers()
    local ex = assert(C.AuraContainers.live.c5.aura["group:g102342"])
    assert(ex.unit == "party1" and ex.recipientText == "Ironbark on Ally", "outgoing bar lost its recipient")
    -- While buttons are sealed in combat, a recipient change defers the label write instead of throwing.
    COMBAT, ACCESS, AURAS_SECRET = true, false, true
    recipients.party1 = nil
    Fire("UNIT_AURA", "party1")
    RunTimers()
    assert(ex.recipientText == nil and C.Auras.pending.c5, "sealed recipient clear was not deferred")
    COMBAT, ACCESS, AURAS_SECRET = false, true, false
    A.FlushPending()
    assert(ex.parts[1] and ex.parts[1].labelText == nil, "post-combat flush did not clear deferred recipient label")
    COMBAT, ACCESS, AURAS_SECRET = true, false, true
    recipients.party1 = true
    Fire("UNIT_AURA", "party1")
    RunTimers()
    assert(ex.recipientText == "Ironbark on Ally" and C.Auras.pending.c5, "sealed recipient cast was not deferred")
    COMBAT, ACCESS, AURAS_SECRET = false, true, false
    A.FlushPending()
    assert(ex.parts[1] and ex.parts[1].labelText == "Ironbark on Ally", "post-combat flush did not paint deferred recipient label")
    do
        recipients.party1, recipients.target, present.target = nil, true, true
        Fire("UNIT_AURA", "party1")
        Fire("PLAYER_TARGET_CHANGED")
        RunTimers()
        local child = assert(ex.parts[1].color)
        assert(ex.unit == "target" and child.unit == ex.unit and R[child.frame].unit == ex.unit, "stack sensor kept old recipient")
        local updates = R[child.frame].updates or 0
        COMBAT, ACCESS, AURAS_SECRET = true, false, true
        Fire("PLAYER_TARGET_CHANGED")
        RunTimers()
        assert(C.Auras.pending.c5 and (R[child.frame].updates or 0) == updates, "sealed stack sensor was not deferred")
        COMBAT, ACCESS, AURAS_SECRET = false, true, false
        A.FlushPending()
        assert(R[child.frame].updates == updates + 1 and not C.Auras.pending.c5, "stack sensor replay did not settle once")
        recipients.party1, recipients.target = true, nil
        Fire("UNIT_AURA", "party1")
        Fire("UNIT_AURA", "target")
        RunTimers()
    end
    externalSecret = true
    Fire("ADDON_RESTRICTION_STATE_CHANGED")
    RunTimers()
    assert(ex.unit == "player" and ex.recipientText == nil, "restricted aura retained its previous recipient")
    externalSecret = false
    recipients.party1, recipients.party2 = nil, true
    Fire("UNIT_AURA", "party1")
    Fire("UNIT_AURA", "party2")
    RunTimers()
    assert(ex.unit == "party2" and ex.recipientText == nil, "secret recipient name must not reach string formatting")
    A.Release("c5")
    A.SetBarMouse("c6", false)
    assert(next(driver.events) == nil, "hidden group bar retained its aura listener")
    A.SetBarMouse("c6", true)
    RunTimers()
    assert(driver.events.UNIT_AURA, "shown group bar failed to resume")
    C.state.preview = true
    A.SetPreview(true)
    assert(next(driver.events) == nil, "a preview retained recipient event work")
    recipients.party1, recipients.party2 = nil, true
    C.state.preview = false
    A.SetPreview(false)
    RunTimers()
    assert(Current().unit == "party2", "leaving preview did not refresh the current recipient")
    COMBAT, ACCESS, AURAS_SECRET = false, true, false
    entry.unit = "player"
    A.Sync("c6")
    assert(not C.AuraContainers.live.c6.aura["group:b198715"] and next(driver.events) == nil,
        "switching back to Me retained the group slot or event driver")
    local own = Live("c6", "player")
    assert(R[own].slots.s1.filter == "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY",
        "Me cannot track the hidden player proxy without self-targeting")
    entry.unit = "both"
    Plan("c6", 2, { entry })
    A.Sync("c6")
    own = Live("c6", "player")
    local target = Live("c6", "target")
    assert(R[own].slots.s1.filter == R[target].slots.s1.filter
        and R[own].slots.s1.filter == "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY",
        "Both must include the same hidden tracking auras on player and target")
    A.Release("c6")
    RunTimers()
    before = reads
    RunTimers()
    assert(reads == before, "recipient tracking scheduled recurring polling")

    -- Cooldown overlays consume the same recipient route only while their
    -- slot can show. Permanently covered icons beyond maxIcons get no slot.
    local overView = View("c5", 1)
    overView.showAura, overView.maxIcons = true, 1
    C.views.c5 = overView
    local host = L.EnsureBar("c5").frame
    local overlay = Aura("c5", "b198717", "b", "group", Set(33763), { family = 1, auraHelpful = true })
    overlay.icon = CreateFrame("Frame", nil, host)
    overlay.icon.layShown = false
    local covered = Aura("c5", "b198718", "b", "group", Set(33763), { family = 1, auraHelpful = true })
    covered.icon = CreateFrame("Frame", nil, host)
    covered.icon.layShown = false
    recipients.party1, recipients.party2 = true, nil
    Plan("c5", 1, { overlay, covered })
    A.Sync("c5")
    local over = C.AuraContainers.live.c5.over
    assert(over["group:b198717"] and not over["group:b198718"], "maxIcons failed to bound group overlay construction")
    for _, rule in ipairs({ "procOnly", "usableOnly", "hideEmpty" }) do
        overlay.ov = { [rule] = true }
        overlay.hideEmpty = rule == "hideEmpty"
        A.Sync("c5")
        assert(over["group:b198718"], rule .. " may free the first place for the next group overlay")
        overView.cooldownFixed = true
        A.Sync("c5")
        assert(not over["group:b198718"], "fixed places retained a permanently covered group overlay")
        overView.cooldownFixed = false
    end
    overlay.ov, overlay.hideEmpty = C.EMPTY, nil
    A.Sync("c5")
    assert(next(driver.events) == nil, "an inactive overlay retained the recipient driver")
    before = reads
    Fire("UNIT_AURA", "party1")
    RunTimers()
    assert(reads == before, "an inactive overlay still read recipient auras")
    overlay.icon.layShown = true
    A.OverlayShown(overlay, true)
    RunTimers()
    assert(over["group:b198717"].unit == "party1" and driver.events.UNIT_AURA,
        "shown overlay did not seed its current recipient")
    A.OverlayShown(overlay, false)
    assert(next(driver.events) == nil, "hidden overlay retained its recipient work")
    A.Release("c5")
    S.CreateFrame = create
end)()
end
]=])
print("suite_cdm_group_buffs_contract: ok " .. (arg[2] or "Mainline"))
