-- Exercise retained Suite selectors through the host's real menu zoom path.
local root = assert(arg[1])
local flavor = arg[2] or "Mainline"
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
local M, P, env, methods = F.M, F.P, F.env, F.world.widgets.Methods
local pack = dofile(root .. "/tools/tests/suite_test_support.lua").SuitePack(root, "esES")
local english = M.Tr
M.Tr = function(text, ...) return pack[text] or english(text, ...) end
assert(P.Tr("Announcements") ~= "Announcements", "fixture did not apply the Suite locale")
local function Noop() end
methods.SetMaxBytes = methods.SetMaxBytes or Noop
methods.SetMotionScriptsWhileDisabled = methods.SetMotionScriptsWhileDisabled or Noop
methods.SetDrawBling = methods.SetDrawBling or Noop
methods.SetSwipeColor = methods.SetSwipeColor or Noop
methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
    self.fixtureCountdown = self.fixtureCountdown or self:CreateFontString(nil, "OVERLAY")
    return self.fixtureCountdown
end
methods.SetMultiLine = methods.SetMultiLine or Noop
methods.SetMaxLetters = methods.SetMaxLetters or Noop
methods.SetFocus = function(self) self.fixtureFocus = true end
methods.ClearFocus = function(self) self.fixtureFocus = false end
env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
env.C_SpecializationInfo.GetActiveSpecGroup = function() return 1 end
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if template == "ScrollFrameTemplate" and not frame.ScrollBar then
        frame.ScrollBar = createFrame("Frame", nil, frame)
        frame.ScrollBar.SetHideIfUnscrollable = Noop
    end
    return frame
end

-- Font hinting can change the local width of an anchored string even when
-- the same text in the UIParent measuring probe stays at its previous width.
local scale, overflow = 1, nil
local function Factor(label)
    local _, button = label:GetPoint(1)
    return button and (button._msuf2SegmentChoice == true or button == overflow) and scale or 1
end
methods.GetUnboundedStringWidth = function(self) return self:GetStringWidth() * Factor(self) end
methods.GetUnboundedStringWidthForText = function(self, text) return #text * 6 * Factor(self) end
local contentWidth = 680
M.GetContentMetrics = function() return contentWidth, 900 end

local zoom = M.GetGeneralDB()
local function SetZoom(value, widthFactor)
    scale = widthFactor
    zoom.slashMenuScale = value
    M.ApplyMenuFrameScale(F.mw.win)
end
local checks = 0
local function CheckButton(button, page)
    local label = assert(P.HM.GetControlLabel(button))
    local _, _, _, left = label:GetPoint(1)
    local _, rightOwner, _, right = label:GetPoint(2)
    if button.chevron and rightOwner == button.chevron then
        local _, _, _, chevronInset = button.chevron:GetPoint(1)
        right = right + chevronInset - button.chevron:GetWidth()
    end
    local available = button:GetWidth() - left + right
    local text = label:GetText()
    assert(text and text ~= "", "visible choice lacks a caption on " .. page)
    assert(available >= label:GetUnboundedStringWidth(), page .. " clipped " .. text)
    checks = checks + 1
end

-- At narrow widths the CDM substitutes one selector for the whole bar strip.
-- Capture only the menu presentation. Exercise its button, choices and navigation.
local function CheckBarChoices(button)
    local page, ui = P.CDMPage, P.CDMPage.ui
    local open, choices, choose = P.W.OpenDropdown
    P.W.OpenDropdown = function(owner, items, selected, pick)
        assert(owner == button and selected == ui.scope, "stale compact bar selection")
        choices, choose = items, pick
    end
    F.MenuWorld.FireScript(button, "OnClick", "LeftButton")
    P.W.OpenDropdown = open
    assert(choices and choices[1].value == "all" and choices[1].text == P.Tr("All bars"), "missing All bars")
    local expected = 1
    for _, slot in ipairs(P.Suite.CDM.SLOTS) do
        if page.Listed(slot.key) then
            expected = expected + 1
            local item = choices[expected]
            assert(item and item.value == slot.key and item.text == page.BarName(slot.key), "missing CDM bar " .. slot.key)
        end
    end
    assert(#choices == expected and expected >= 3, "unexpected CDM choices")
    local custom = false
    for index = #choices, 1, -1 do
        local slot = choices[index].value
        if slot == "c1" then custom = true end
        choose(slot)
        assert(ui.scope == slot, "dropdown did not open CDM bar " .. slot)
        if button:IsVisible() then
            local label = slot == "all" and P.Tr("All bars") or page.ShortName(slot)
            assert(P.HM.GetControlLabel(button):GetText() == label, "wrong compact CDM label " .. slot)
            CheckButton(button, page.PAGE)
        else
            CheckButton(slot == "all" and ui.allTab or ui.chips[slot], page.PAGE)
        end
    end
    assert(custom, "compact CDM lost the custom bar")
    return #choices
end

-- The Minimap page has no tabs (one accordion list), so it has no segment choices to audit here.
-- The Chat page runs on the editor shell (Basics|All, All|On only); suite_editor_shell_contract audits the shell.
-- Buff Reminders is audited with its three homes tabs and the view switch of its preview toolbar.
-- Exercise both the compact selectors and a row wide enough for the translated tabs at every zoom.
local function Audit(page, width)
    SetZoom(.80, 1)
    contentWidth = width
    if page == "suite_cooldownManager" then
        local config = P.S.Config("cooldownManager")
        config.c1_on, config.c1_name = true, "Editor test"
    end
    assert(M.SelectPage(page), "could not open " .. page)
    F.mw:RunTimers(1000)
    if page == "suite_cooldownManager" then
        -- The fixture sends no size events: the editor gets the room the client gives it, so its bar tabs lay out.
        local ui = assert(P.CDMPage.ui, "the page has no editor")
        ui.head:SetWidth(contentWidth)
        ui.body:SetSize(contentWidth, 700)
        ui:Layout()
    end
    if page == "suite_buffReminders" then
        -- The fixture sends no size events: give the editor the room the client would, so the preview toolbar lays out.
        local ui = assert(P.BuffRemindersAdapter.page.ui, "the page has no editor")
        ui.body:SetSize(contentWidth, 700)
        ui:Layout()
        ui.preview.toolbar:Layout(contentWidth)
    end
    local count, compact = 0, 0
    if page == "suite_actionbars" then overflow = P.EditorRegistry.Module("actionbars").nav.ui.selector.more end
    for _, input in ipairs({ { .68, 1.18 }, { .92, 1.24 }, { .80, 1 } }) do
        SetZoom(input[1], input[2])
        local before = count
        for _, frame in ipairs(F.world.widgets.frames) do
            -- The moving selection fill on the 8.0 host is a second button with a hidden, empty label.
            if frame._msuf2SegmentChoice == true and frame:IsVisible() and assert(P.HM.GetControlLabel(frame)):IsVisible() then
                CheckButton(frame, page)
                count = count + 1
            end
        end
        if overflow then assert(count > before, "all action bar tabs disappeared into More") end
        local extra = overflow or page == "suite_cooldownManager" and P.CDMPage.ui.choose
        if extra and extra:IsVisible() then
            CheckButton(extra, page)
            count, compact = count + 1, compact + 1
            if page == "suite_cooldownManager" then
                count = count + CheckBarChoices(extra)
            elseif overflow then
                -- Selecting an overflow item replaces the caption. Check each hidden choice at this zoom.
                local bar = P.EditorRegistry.Module("actionbars").nav.ui.selector
                local width, seen = extra:GetWidth(), 0
                for i, button in ipairs(bar.buttons) do
                    if not button:IsShown() then
                        local value = bar.values[i]
                        bar:SetValue(value.value)
                        F.MenuWorld.FireScript(bar, "OnSizeChanged", bar:GetWidth(), bar:GetHeight())
                        assert(extra:IsVisible() and extra:GetWidth() == width, "overflow moved after selection")
                        assert(P.HM.GetControlLabel(extra):GetText() == P.Tr(value.text), "wrong overflow label")
                        CheckButton(extra, page)
                        seen = seen + 1
                    end
                end
                assert(seen > 0, "overflow has no choices")
                count = count + seen
                bar:Refresh()
            end
        end
        if page == "suite_cooldownManager" then
            assert(P.CDMPage.ui.chips.c1:IsVisible() ~= extra:IsVisible(), "missing or duplicate CDM selector")
        end
        assert(count > before, "no visible selectors at this zoom on " .. page)
    end
    assert(count >= 9, "fixture did not visit the selectors on " .. page)
    if page == "suite_cooldownManager" and width == 1400 then
        assert(P.CDMPage.ui.chips.c1:IsVisible() and P.CDMPage.ui.chips.c1.chevron, "custom chip was not audited")
    end
    if width == 720 or width == 1100 then assert(compact > 0, "compact selector was not audited on " .. page) end
    if width == 1400 then assert(count - compact >= 9, "wide tab coverage lost on " .. page) end
    overflow = nil
    M.SelectPage("home")
end

for _, page in ipairs({ "suite_nameplates", "suite_qualityOfLife", "suite_cooldownManager",
    "suite_actionbars", "suite_hud", "suite_buffReminders" }) do
    Audit(page, page == "suite_actionbars" and 720 or page == "suite_hud" and 950 or page == "suite_cooldownManager" and 1100 or 680)
    if page == "suite_cooldownManager" or page == "suite_actionbars" then
        M.InvalidatePage(page)
        Audit(page, 1400)
    end
end

print("PASS Suite menu zoom tabs " .. flavor .. " " .. checks .. " captions")
