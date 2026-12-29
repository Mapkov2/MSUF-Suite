-- "Show all bars" on the real Action Bars page and dropdown, on both clients and both supported hosts (MSUF 7.0's
-- binding drops a pick of the shown value, 8.0's can pass it on): picking the shown shared mode lets every bar follow
-- it with one write and one undo step, writes nothing once every bar follows, and is refused in combat.
-- usage: lua suite_actionbars_shared_mode_contract.lua <root>
local root = assert(arg[1]):gsub("\\", "/")
local ID = "actionbars"

local function Open(flavor, host)
    arg[2], arg[3], arg[4] = flavor, host, "fixture"
    local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
    arg[2], arg[3], arg[4] = nil, nil, nil
    local methods = F.world.widgets.Methods
    methods.SetDrawBling = methods.SetDrawBling or function() end
    methods.SetSwipeColor = methods.SetSwipeColor or function() end
    methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
        self.countdownFont = self.countdownFont or self:CreateFontString(nil, "OVERLAY")
        return self.countdownFont
    end
    return F
end

local function Check(flavor, host)
    local F = Open(flavor, host)
    local M, P = F.M, F.P
    local VIS = P.Suite.ActionBarEnum.VISIBILITY
    assert(M.SyncExternalHistoryState(), "no undo baseline")
    local values = { enabled = true, globalVisibility = VIS.MOUSEOVER }
    for bar = 1, P.Suite.ActionBarCount do
        values["bar" .. bar .. "Visibility"], values["bar" .. bar .. "UseGlobalVisibility"] = VIS.ALWAYS, false
    end
    values.bar12Visibility = VIS.NEVER
    P.SetMany(ID, values)
    assert(M.SelectPage("suite_actionbars"))
    F.mw:RunTimers(1000)
    local mod = P.EditorRegistry.Module(ID)
    mod.nav.ui.body:SetSize(1240, 640)
    mod.nav.ui:Layout()
    mod.adapter.SetScope("all")
    assert(mod.nav.Reveal("globalVisibility"))
    F.mw:RunTimers(1000)
    local field = mod.allSettings.Reveal(mod.nav.ui, "globalVisibility", { quiet = true }).widgets[1]
    local writes, SetMany = 0, P.S.SetMany
    P.S.SetMany = function(...)
        writes = writes + 1
        return SetMany(...)
    end
    -- What the host's list does with a clicked entry; returns the writes and the undo steps it made.
    local function Pick(mode)
        local steps = #M.historyUndo
        writes = 0
        field:SetValue(mode)
        field._msuf2OnValueChanged(mode)
        F.mw:RunTimers(1000)
        return writes, #M.historyUndo - steps
    end
    local function Mode(bar) return P.Suite.ActionBarVisibilityMode(P.S.Config(ID), bar) end
    local function Expect(wantWrites, wantSteps, mode, what)
        local wrote, steps = Pick(mode)
        assert(wrote == wantWrites and steps == wantSteps, ("%s: %d writes, %d undo steps"):format(what, wrote, steps))
    end

    -- The host keeps the world's lockdown query, the Suite reads the fixture's.
    local InCombat = F.env.InCombatLockdown
    F.world.widgets:SetCombat(true)
    F.env.InCombatLockdown = function() return true end
    Expect(0, 0, VIS.MOUSEOVER, "a pick in combat")
    F.world.widgets:SetCombat(false)
    F.env.InCombatLockdown = InCombat
    assert(Mode(1) == VIS.ALWAYS, "a pick in combat moved the bars")

    Expect(1, 1, VIS.MOUSEOVER, "the shown mode while the bars keep their own")
    assert(Mode(1) == VIS.MOUSEOVER and Mode(11) == VIS.MOUSEOVER and Mode(12) == VIS.NEVER, "the bars do not follow the picked mode")
    Expect(0, 0, VIS.MOUSEOVER, "a mode every bar follows")
    Expect(1, 1, VIS.COMBAT, "another mode")
    assert(Mode(1) == VIS.COMBAT and field:GetValue() == VIS.COMBAT, "another mode did not reach the bars")
    assert(M.Undo() and Mode(1) == VIS.MOUSEOVER and M.Undo() and Mode(1) == VIS.ALWAYS and Mode(11) == VIS.ALWAYS,
        "two undo steps did not give the bars their own mode back")
end

for _, version in ipairs({ "7.0", "8.0" }) do
    for _, flavor in ipairs({ "Mainline", "Forever" }) do
        local ok, message = pcall(Check, flavor, root .. "/../MidnightSimpleUnitFrames-" .. version)
        assert(ok, ("MSUF %s %s: %s"):format(version, flavor, tostring(message)))
    end
end
print("Show all bars: the shown mode counts on MSUF 7.0 and 8.0, Mainline and Forever")
