-- What a player sets for a whole friendly plate and for its name also holds while Blizzard shows only the name, the
-- shipped display: where it shows, opacity, scale, the casting rules, range and click area. The same plate with its bar
-- is the control. Bar decorations and extra texts stay off, and without such a rule a names-only plate gets no extra work.
-- Client stubs and load order: suite_nameplates_contract.lua up to module:Enable().
local root = assert(arg[1], "usage: lua5.1 suite_nameplate_player_names_contract.lua <suite-root>")
local file = assert(io.open(root .. "/tools/tests/suite_nameplates_contract.lua", "rb"))
local code = file:read("*a"):gsub("\r", "")
file:close()
local ENABLE = "\nmodule:Enable()\n"
code = code:sub(1, assert(code:find(ENABLE, 1, true), "the nameplate harness lost its start") + #ENABLE - 1)

local checks = [==[
do
    local enemyReaction, enemyAttack = UnitReaction, UnitCanAttack
    -- Extensions keeps an independent regeneration listener while a released frame cannot be restored.
    S.CreateFrame = function()
        local frame = CreateFrame("Frame")
        function frame:RegisterEvent(event) self.event = event end
        function frame:UnregisterEvent(event) if self.event == event then self.event = nil end end
        return frame
    end
    local function Friendly(on)
        UnitReaction = on and function() return 5 end or enemyReaction
        UnitCanAttack = on and function() return false end or enemyAttack
        UnitIsFriend = function() return on end
        badgeUnit.player, uf.isFriend, uf.isPlayer = on, on, on
    end
    RAID_CLASS_COLORS = { MAGE = { r = .25, g = .78, b = .92 } }
    GetClassAtlas = function(token) return "classicon-" .. token end
    UnitClass, GetGuildInfo = function() return "Mage", "MAGE" end, function() return "Guild" end
    canaccesstable = function() return true end
    local inRange = true
    C_Spell = { DoesSpellExist = function() return true end, GetOverrideSpell = function(spell) return spell end,
        IsSpellInRange = function() return inRange end }
    for _, region in pairs({ name, bar.Text, bar.LeftText, bar.RightText }) do
        function region:CanBeAccessedInContext() return true end
    end
    function uf:GetScale() return self.scale or 1 end
    function uf:SetScale(value) self.scale = value end
    -- Blizzard clears the click area of a names-only plate itself (NamePlateUnitFrameMixin:UpdateHitTestArea).
    local area, areaCalls = nil, 0
    function plate:CanChangeHitTestPoints() areaCalls = areaCalls + 1 return not combat end
    function plate:GetHitTestPoints() return area end
    function plate:SetHitTestPoints(points) assert(not combat) area = points end
    function plate:ClearAllHitTestPoints() assert(not combat) area = {} end
    local labels, createLabel = 0, uf.CreateFontString
    function uf:CreateFontString(...) labels = labels + 1 return createLabel(self, ...) end

    local plain, base, names = private.FriendlyNames.plain, {}, nil
    for key, value in pairs(module.config) do base[key] = value end
    local function Fire(event, ...) if events[event] then events[event](module, event, ...) end end
    local shown = true
    C_NamePlate.GetNamePlates = function() return shown and { plate } or {} end
    local function Remove() Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1") shown = false end
    local function Add() shown = true Fire("NAME_PLATE_UNIT_ADDED", "nameplate1") end
    local function Setup(rules)
        module.config = {}
        for key, value in pairs(base) do module.config[key] = value end
        for key, value in pairs(rules) do module.config[key] = value end
        module.config.friendlyNamesOnly = names and 2 or 4
        uf.showOnlyName, badgeUnit.namesOnly, area = names, names, names and {} or { { point = "CENTER" } }
        NS.NameplateKinds.Resolve(module.config)
        shown = true
        module:Refresh()
        Remove()
        Add()
        assert(private.UnitKinds[uf] == "friendlyPlayer" and (plain[uf] == true) == names, "expected friendly player, got " .. tostring(private.UnitKinds[uf]) .. " names=" .. tostring(names) .. " plain=" .. tostring(plain[uf]))
    end
    local function Expect(what, alpha, scale, label)
        local got = ("%g %g %g"):format(uf:GetAlpha(), uf:GetScale(), name:GetAlpha())
        local want = ("%g %g %g"):format(alpha or 1, scale or 1, label or 1)
        assert(got == want, ("%s, %s: plate alpha, plate scale and name alpha are %s instead of %s"):format(
            names and "only the name" or "with its bar", what, got, want))
    end
    local function Cast(on)
        castDuration = on and {} or nil
        Fire(on and "UNIT_SPELLCAST_START" or "UNIT_SPELLCAST_STOP", "nameplate1", "cast", 1, 7)
    end
    local function Combat(on)
        combat = on
        Fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end
    local function Zone(kind)
        instanceType = kind
        Fire("ZONE_CHANGED_NEW_AREA")
    end
    local function Focus(unit)
        focusUnit = unit
        Fire("PLAYER_FOCUS_CHANGED")
    end

    local function Places()
        Setup({ friendlyContextEnabled = true, friendlyPlayerWorldVisible = false })
        areaCalls = 0
        Expect("hidden outside", 0)
        Zone("party")
        Expect("hidden outside, now in a dungeon", 1)
        Zone("none")
        Expect("hidden outside, back outside", 0)
        Remove()
        Expect("a removed plate", 1)
        Combat(true)
        Add()
        -- With its bar the plate waits: its click area can only go after the fight. A names-only plate has none.
        if names then Expect("hidden outside, added in combat", 0) end
        Remove()
        Combat(false)
        Expect("removed in combat", 1)
        assert(not names or areaCalls == 0, "a names-only plate asked for the click area Blizzard already took away")
        Setup({ friendlyContextEnabled = true, friendlyPlayerOpacity = 40, friendlyPlayerScale = 150 })
        Expect("opacity and scale", .4, 1.5)
        Setup({ enemyContextEnabled = true })
        Expect("only enemies have rules")
        Setup({ friendlyContextEnabled = true, friendlyPlayerOpacity = 40 })
        Setup({})
        Expect("no plate has rules")
    end
    local function Casting()
        for mode, idle in pairs({ [2] = 0, [3] = 1 }) do
            Setup({ friendlyContextEnabled = true, friendlyPlayerCastVisibility = mode })
            for _, fight in ipairs(names and { false, true } or { false }) do
                Combat(fight)
                Expect("casting rule, idle", idle)
                Cast(true)
                Expect("casting rule, casting", 1 - idle)
                Cast(false)
                Expect("casting rule, after the cast", idle)
            end
            Combat(false)
        end
        Setup({ friendlyNameDuringCast = 3, friendlyCastingScaleEnabled = true, friendlyCastingScalePercent = 120 })
        Expect("name while casting, idle")
        Cast(true)
        Expect("name hidden and plate scaled while casting", 1, 1.2, 0)
        Cast(false)
        Expect("name while casting, after the cast")
        Setup({ friendlyCastingScaleEnabled = true, friendlyCastingScalePercent = 120 })
        Cast(true)
        Expect("only scaled while casting", 1, 1.2)
        Cast(false)
        Expect("only scaled while casting, after the cast")
    end
    -- Enemies follow casts here. The casts of a names-only plate, whose castbar stays Blizzard's, start work only for a
    -- rule of its own that follows them: none of these does.
    local function OtherCasts()
        for rule, value in pairs({ friendlyPlayerOpacity = 40, friendlyPlayerScale = 150, friendlyPlayerWorldVisible = false,
            friendlyFadeOutOfCombat = true, friendlyRangeEnabled = true, friendlyClickboxEnabled = true, friendlyFocusScaleEnabled = true }) do
            Setup({ friendlyContextEnabled = true, [rule] = value, enemyCastTimeEnabled = true, enemyContextEnabled = true,
                enemyNpcCastVisibility = 3 })
            local extensions, castTimes, work = private.Extensions, module.castTimes, 0
            local onCast = extensions.OnCast
            function extensions.OnCast(...) work = work + 1 return onCast(...) end
            module.castTimes = setmetatable({}, { __index = function(_, castbar) work = work + 1 return castTimes[castbar] end })
            Cast(true)
            Cast(false)
            extensions.OnCast, module.castTimes = onCast, castTimes
            assert(extensions.inUse and (not names or extensions.names), rule .. " is no rule of this plate")
            assert(work == (names and 0 or 4), ("%s, %s: a cast started work %d times"):format(
                names and "only the name" or "with its bar", rule, work))
        end
    end
    local function Fades()
        Setup({ friendlyFadeOutOfCombat = true, friendlyFadeOutOfCombatAlpha = 50 })
        Expect("faded out of combat", .5)
        Combat(true)
        Expect("faded out of combat, in combat", 1)
        Combat(false)
        Expect("faded out of combat, after combat", .5)
        Setup({ friendlyFadeHealth = 60, friendlyNameDuringCast = 2, friendlyNameCastAlpha = 50 })
        Expect("the name follows the bar opacity", 1, 1, .6)
        Cast(true)
        Expect("the name follows the bar opacity and the cast", 1, 1, .3)
        Cast(false)
        Setup({ friendlyFadeHealth = 60, friendlyFadeKeepText = true, friendlyFocusScaleEnabled = true, friendlyFocusScalePercent = 130 })
        Expect("the name keeps full opacity")
        Focus("nameplate1")
        Expect("focus scale", 1, 1.3)
        Focus(nil)
        Expect("focus lost")
    end
    local function RangeAndClicks()
        targetUnit, inRange = "nameplate1", false
        Setup({ friendlyRangeEnabled = true, friendlyRangeSpell = 5, friendlyRangeAlpha = 30 })
        Expect("target out of range", .3)
        targetUnit, inRange = nil, true
        Fire("PLAYER_TARGET_CHANGED")
        Expect("no target")
        Setup({ friendlyClickboxEnabled = true, friendlyClickboxWidth = 200, friendlyClickboxHeight = 60 })
        assert(area[1].offsetX == -100 and area[2].offsetY == -30, "the friendly click area has no effect")
        Remove()
        assert(#area == (names and 0 or 1), "a removed plate kept the friendly click area")
        Add()
    end
    -- Above-bar styles use the name's top left and the bar's bottom right (UpdateHitTestArea).
    local function MovedNameClicks()
        names = false
        Setup({})
        local setup = NamePlateSetupOptions
        local style, spacing, height = setup.unitNameAnchorStyle, setup.healthBarToNameAboveSpacing, setup.healthBarFontHeight
        setup.unitNameAnchorStyle, setup.healthBarToNameAboveSpacing, setup.healthBarFontHeight = 2, 2, 12
        local native = {
            { point = "TOPLEFT", relativeTo = name, relativePoint = "TOPLEFT", offsetX = -14, offsetY = 0 },
            { point = "BOTTOMRIGHT", relativeTo = bar, relativePoint = "BOTTOMRIGHT", offsetX = 10, offsetY = -7 },
        }
        area = native
        local getPoint, getJustify = name.GetPoint, name.GetJustifyH
        name.GetPoint = function(self, index) return unpack(self.points[index]) end
        name.GetJustifyH = function(self) return self.justify or "LEFT" end
        module.config.friendlyNameRelativeAnchor = 7 -- Right
        module:Refresh()
        assert(name.points[1][1] == "RIGHT" and name.points[1][2] == bar, "the repro did not move the name")
        assert(area[1].relativeTo == bar and area[1].relativePoint == "TOPLEFT" and area[1].offsetX <= 0
            and area[1].offsetY >= 0 and area[2].relativeTo == bar, "moving the name took clicks away from the bar")
        assert(native[1].relativeTo == name, "the saved native area was modified")
        module.config.friendlyClickboxEnabled = true
        module:Refresh()
        assert(area[1].relativePoint == "CENTER", "a moved name overrode the custom click area")
        module.config.friendlyClickboxEnabled = false
        module.config.friendlyNameRelativeAnchor = 1
        module:Refresh()
        name.GetPoint, name.GetJustifyH = getPoint, getJustify
        assert(area == native, "resetting the name did not restore Blizzard's click area")
        module.config.friendlyNameOffsetY = -40
        module:Refresh()
        Remove()
        Combat(true)
        Add()
        assert(area == native and module.pendingPlates[uf], "the locked click area was not deferred")
        Combat(false)
        assert(area[1].relativeTo == bar, "the bar remained unclickable after combat")
        Remove()
        local modern = { { point = "TOPLEFT", relativeTo = bar, relativePoint = "TOPLEFT", offsetX = -10, offsetY = 7 }, native[2] }
        setup.unitNameAnchorStyle, area = 1, modern
        Add()
        assert(area == modern, "the native bar-only click area was replaced")
        setup.unitNameAnchorStyle, setup.healthBarToNameAboveSpacing, setup.healthBarFontHeight = style, spacing, height
        Setup({})
    end
    -- The bar comes and goes (UpdateShowOnlyName) and the rules stay. A pooled frame hands nothing to its next unit.
    local function Switches()
        Setup({ friendlyContextEnabled = true, friendlyPlayerOpacity = 40, friendlyPlayerScale = 150, friendlyRaidRelativeAnchor = 2 })
        for _ = 1, 2 do
            uf.showOnlyName = false
            fontHook(uf)
            assert(not plain[uf] and raidFrame.points[1][1] == "RIGHT", "the bar came back without its own layout rules")
            Expect("the bar came back", .4, 1.5)
            uf.showOnlyName = true
            fontHook(uf)
            assert(plain[uf] and raidFrame.points[1][1] == "BOTTOM", "a names-only plate kept the raid marker place of the bar")
            Expect("the bar went away", .4, 1.5)
        end
        Remove()
        uf.showOnlyName = false
        Friendly(false)
        Add()
        assert(private.UnitKinds[uf] == "enemyNpc", "the stub is no enemy")
        Expect("the next enemy on the frame")
        Remove()
        Friendly(true)
    end
    local function GroupIndicators()
        local raid, roster = UnitInRaid, GetRaidRosterInfo
        UnitInRaid = function() return 2 end
        GetRaidRosterInfo = function(index) assert(index == 2) return "Player", 0, 4 end
        local function Upvalue(fn, key)
            for i = 1, 60 do
                local k, v = debug.getupvalue(fn, i)
                if k == key then return v end
                if not k then break end
            end
            error("missing " .. key)
        end
        Setup({ friendlyStatusGroup = true, friendlyStatusGroupLayer = 3, friendlyStatusGroupSize = 12,
            friendlyStatusGroupColor = "FFFFFF", nameplateGroupPointer = true, friendlyNameplateMarkerX = 12,
            friendlyNameplateMarkerY = -7 })
        local group = Upvalue(private.Status.Apply, "plates")[uf].active.StatusGroup
        assert(group.frame:IsShown() and group.frame.points[1][2] == name and group.content.text == 4, "raid group on plain name")
        local marker = Upvalue(private.Extensions.Apply, "states")[uf].unitMarker
        assert(marker.groupShown and marker.x == 12 and marker.y == -7, "group pointer on plain name")
        UnitInRaid, GetRaidRosterInfo = raid, roster
        Setup({})
        assert(not group.frame:IsShown() and not marker.frame:IsShown(), "orphan group indicators")
    end
    -- Class icons follow the name. Other plate decorations stay off.
    local function OnlyTheName()
        local before, created = labels, uf.created
        grouped = true
        Setup({ friendlyContextEnabled = true, friendlyPlayerOpacity = 40, nameplateGroupPointer = true,
            friendlyExtraTextGuild = true, friendlyIdentityIcons = 2 })
        Expect("opacity beside icons and texts", .4)
        assert(labels == before and (uf.created or 0) <= (created or 0) + 1, "unexpected names-only decorations")
        local icon = uf.textures[#uf.textures]
        assert(icon.atlas == "classicon-MAGE" and icon:IsShown(), "missing class on player name")
        local reads, class = 0, UnitClass
        UnitClass = function(...) reads = reads + 1 return class(...) end
        for i = 1, 10 do private.FriendlyNames.PaintPlain(uf) end
        grouped = false
        assert(reads == 0, "unchanged player re-read its class")
        UnitClass = class
        local secret = C_Secrets.ShouldUnitIdentityBeSecret
        C_Secrets.ShouldUnitIdentityBeSecret = function() return true end
        Fire("UNIT_NAME_UPDATE", "nameplate1")
        assert(not icon:IsShown(), "class leaked after identity became restricted")
        C_Secrets.ShouldUnitIdentityBeSecret = secret
        Fire("UNIT_NAME_UPDATE", "nameplate1")
        assert(icon:IsShown(), "class did not recover")
        Setup({ friendlyIdentityIcons = 2, friendlyIdentityIconRight = true, friendlyIdentityIconX = 12,
            friendlyIdentityIconY = -7, friendlyIdentityIconSize = 21 })
        local point = icon.points[1]
        assert(point[1] == "LEFT" and point[2] == name and point[3] == "RIGHT" and point[4] == 12 and point[5] == -7,
            "custom class icon anchor")
        assert(icon.width == 21, "custom icon size")
        local width, justify = 84, "CENTER"
        local getWidth, getStringWidth, getJustify = name.GetWidth, name.GetStringWidth, name.GetJustifyH
        name.GetWidth = function() return 180 end
        name.GetStringWidth = function() return width end
        name.GetJustifyH = function() return justify end
        local function AtText(right, align, textWidth, expected)
            width, justify = textWidth, align
            Setup({ friendlyIdentityIcons = 2, friendlyIdentityIconRight = right, friendlyIdentityIconX = right and 3 or -3 })
            local point = icon.points[1]
            assert(point[4] == expected, ("class icon anchored to the empty name span: %s vs %s"):format(point[4], expected))
        end
        AtText(false, "CENTER", 84, 45)
        width = 112
        private.Extensions.OnAnchors(uf)
        assert(icon.points[1][4] == 31, "class icon ignored a native layout change")
        AtText(false, "CENTER", "secret", -3)
        AtText(true, "CENTER", 84, -45)
        AtText(false, "RIGHT", 84, 93)
        AtText(true, "LEFT", 84, -93)
        AtText(false, "LEFT", 84, -3)
        AtText(true, "RIGHT", 84, 3)
        AtText(false, "CENTER", 240, -3)
        name.GetWidth, name.GetStringWidth, name.GetJustifyH = getWidth, getStringWidth, getJustify
        Setup({ enemyContextEnabled = true, enemyPlayerOpacity = 40, enemyNameDuringCast = 3, enemyClickboxEnabled = true })
        assert(not icon:IsShown(), "reused frame kept its class")
        assert(not private.Extensions.names, "rules of other plates gave the names-only friendly players extra work")
    end
    local nativeHook, updateName = hooksecurefunc
    hooksecurefunc = function(frame, ...)
        if frame == "CompactUnitFrame_UpdateName" then updateName = ... return end
        return nativeHook(frame, ...)
    end
    local function Realm()
        local native = UnitName
        function name:GetText() return self.text end
        UnitName = function() return "Player", "Realm" end
        for _, suffix in ipairs({ " (*)", "-Realm", " (Realm)" }) do
            Remove()
            name:SetText("Player" .. suffix)
            Setup({ friendlyRealm = 3 })
            assert(name:GetText() == (NS.Client.isForever and "Player" .. suffix or "Player"), "realm suffix " .. suffix)
            if not NS.Client.isForever then
                local saved = UnitName
                UnitName = function() error("re-read the same player on native repaint") end
                name:SetText("Player" .. suffix)
                updateName(uf)
                UnitName = saved
                assert(name:GetText() == "Player", "native update lost the bare player name")
            end
            module.config.friendlyRealm = 2
            module:Refresh()
            assert(name:GetText() == "Player" .. suffix, "native realm not restored")
        end
        UnitName = native
    end
    local function EnemyPlayer()
        local visual = NS.HostBridge.ClassVisual
        local box = uf.CastBarsContainer
        box.GetAlpha, box.SetAlpha, box.IsProtected = bar.GetAlpha, bar.SetAlpha, bar.IsProtected
        NamePlateSetupOptions.healthBarToNameAboveSpacing = 2
        name.GetJustifyH = function(self) return self.justify or "CENTER" end
        NS.HostBridge.ClassVisual = function(class, pack)
            assert(class == "MAGE", "wrong cached class")
            return { texture = pack, left = 0, right = 1, top = 0, bottom = 1 }
        end
        for _, only in ipairs({ false, true }) do
            Setup({ enemyIdentityIcons = 5, enemyHideRealm = true, enemyPlateNameOnly = only })
            Remove()
            Friendly(false)
            badgeUnit.player, uf.isPlayer, uf.showOnlyName = true, true, false
            name:SetText("Player (*)")
            Add()
            assert(private.UnitKinds[uf] == "enemyPlayer", "expected enemy player")
            local icon
            for _, texture in ipairs(uf.textures) do
                if texture.texture == "RONDO_COLOR" and texture:IsShown() then icon = texture end
            end
            assert(icon and name:GetText() == (NS.Client.isForever and "Player (*)" or "Player"), "enemy icon and realm")
            module.config.enemyIdentityIcons = 6
            module:Refresh()
            assert(icon:IsShown() and icon.texture == "RONDO_WOW", "icon pack not updated on the pooled player")
            Remove()
            badgeUnit.player, uf.isPlayer = false, false
            name:SetText("Player (NPC)")
            Add()
            assert(not icon:IsShown() and name:GetText() == "Player (NPC)", "recycled NPC lost subtitle or inherited class")
            Remove()
            Friendly(true)
        end
        NS.HostBridge.ClassVisual = visual
    end
    local function RestrictedName()
        Setup({ friendlyNameDuringCast = 3 })
        local alpha, set = name.GetAlpha, name.SetAlpha
        local blocked = true
        function name:CanBeAccessedInContext() return not blocked end
        function name:GetAlpha() assert(not blocked, "restricted name alpha read") return alpha(self) end
        function name:SetAlpha(value) assert(not blocked, "restricted name alpha write") set(self, value) end
        Cast(true)
        assert(module.pendingPlates[uf], "the denied name got no retry")
        blocked = false
        Combat(false)
        Expect("the held cast rule resumed", 1, 1, 0)
        blocked = true
        Cast(false)
        blocked = false
        Combat(false)
        Expect("the held name alpha was restored")

        Cast(true)
        Expect("before release", 1, 1, 0)
        blocked = true
        Remove()
        blocked = false
        Combat(false)
        Expect("released name after combat")
        castDuration = nil
        Add()
        Cast(true)
        blocked = true
        uf.name = "secret"
        Cast(false)
        uf.name, blocked = name, false
        Combat(false)
        Expect("a secret replacement did not discard the old name")
        uf.name = "secret"
        Cast(true)
        assert(module.pendingPlates[uf], "a secret cast name got no retry")
        uf.name = name
        Combat(false)
        Expect("the cast resumed on the public name", 1, 1, 0)
        blocked = true
        local replacement = Region()
        uf.name = replacement
        Cast(false)
        Cast(true)
        assert(replacement:GetAlpha() == 1, "the new label displaced an unrestored original")
        blocked = false
        Combat(false)
        assert(name:GetAlpha() == 1 and replacement:GetAlpha() == 0, "the replacement lost the old label's restore")
        Cast(false)
        assert(replacement:GetAlpha() == 1, "the replacement label stayed hidden")
        uf.name = name
        name.GetAlpha, name.SetAlpha = alpha, set
    end
    -- Health bars, names: party / raid. Every friendly player keeps Blizzard's bar; only names outside the group go.
    local BARS, BARS_GROUP_NAMES = 4, 5
    local function GroupNames()
        names, grouped = false, false
        Setup({})
        local function Shown(what, label)
            assert(cvars.nameplateShowOnlyNameForFriendlyPlayerUnits == "0", what .. ": Blizzard removes the friendly health bars")
            assert(plain[uf] == nil and bar:GetAlpha() == 1, what .. ": the plate lost its bar")
            assert(name:GetAlpha() == label, ("%s: the name has alpha %s"):format(what, name:GetAlpha()))
        end
        module.config.friendlyNamesOnly = BARS_GROUP_NAMES
        NS.NameplateKinds.Resolve(module.config)
        module:Refresh()
        Shown("a stranger", 0)
        for _, instance in ipairs({ false, true }) do
            private.Roles.inInstance = instance
            grouped = true
            Fire("GROUP_ROSTER_UPDATE")
            Shown("a stranger who joined the group", 1)
            grouped = false
            Fire("GROUP_ROSTER_UPDATE")
            Shown("a player who left the group", 0)
        end
        private.Roles.inInstance = false
        combat = true
        Remove()
        Add()
        Shown("a stranger's new plate in combat", 0)
        combat = false
        module.config.friendlyNamesOnly = BARS
        module:Refresh()
        Shown("Health bars again", 1)
    end
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        Friendly(true)
        GroupNames()
        MovedNameClicks()
        for _, only in ipairs({ false, true }) do
            names = only
            Realm()
            Places()
            Casting()
            OtherCasts()
            Fades()
            RangeAndClicks()
        end
        RestrictedName()
        Switches()
        OnlyTheName()
        GroupIndicators()
        EnemyPlayer()
        Setup({ friendlyContextEnabled = true, friendlyPlayerOpacity = 40, friendlyPlayerScale = 150 })
        module.active = false
        module:Disable()
        Expect("the module switched off")
        module.active = true
        module:Enable()
    end
end
print("Suite nameplates: whole-plate rules on names-only friendly players passed")
]==]
assert(loadstring(code .. checks, "@suite_nameplate_player_names_contract.lua"))(...)
