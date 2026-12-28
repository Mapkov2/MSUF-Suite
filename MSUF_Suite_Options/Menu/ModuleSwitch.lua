local _, P = ...
-- The module switch (owner 2026-12-19): one big On/Off switch that turns a whole module page off. It stands at the
-- right of the head row of the page's All tab (the first tab of a page without one, EditorTopBar spec.switch).
-- An off module's addon is not loaded at login (Suite.lua ApplyModule), so after a reload nothing of it runs.
-- A page with a lead module is on while the lead is on. A page of many modules (Chat, HUD, Tooltips) is on unless
-- the switch turned it off: off keeps the ids it turned off in the profile
-- (suite.pagesOff[page]) and on turns exactly those on again. Undo gives the modules their own switches back, so
-- such a page counts as off only while none of its modules is on. An off page shows Switch.OffCard (Register.lua
-- PageBuilder) instead of its editor and preview, so the open menu loads nothing of it either. The other modules a
-- lead page shows (tools it hosts, Quality of Life helpers it owns) run without the lead: the card keeps them with
-- all their settings.
--   Switch.Has(page), Switch.On(page), Switch.Set(page, on) (asks for the reload after off),
--   Switch.Bind(ctx, parent, page, meta) -> the bound control (its label at its left), Switch.Width(page),
--   Switch.OffCard(ctx, page), Switch.Built(page) and Switch.RefreshShape() (P.RefreshModulePageShape, run by
--   P.Refresh: an open page swaps between its editor and the card when the switch, Undo or a profile changed it).
local M, T, Tr, HM, W, S = P.M, P.T, P.Tr, P.HM, P.W, P.S
local Switch = {}
P.ModuleSwitch = Switch

-- The lead module of each page with a switch; false for a page of many modules (Tooltips: every module of the
-- Tooltips AddOn, so off leaves that AddOn unloaded).
local LEADS = {
    suite_nameplates = "nameplates", suite_cooldownManager = "cooldownManager", suite_buffReminders = "buffReminders",
    suite_actionbars = "actionbars", suite_minimap = "minimap", suite_damageMeter = "damageMeter", suite_bags = "bags",
    suite_dataTexts = "dataTexts",
    suite_chat = false, suite_hud = false, suite_tooltips = false,
}
-- The pill (track, knob and the knob's inset), the gap to the label at its left and the On/Off word's inset.
local TRACK_W, TRACK_H, KNOB, KNOB_PAD, LABEL_GAP, WORD_PAD = 64, 26, 20, 3, 8, 9
Switch.LABEL_GAP = LABEL_GAP

local titles
local function Title(page)
    if not titles then
        titles = {}
        for _, entry in ipairs(P.pages) do titles[entry.key] = entry.title or entry.label end
    end
    return titles[page] or page
end

-- An unavailable lead keeps its switch: the saved choice stays the player's (the module starts once it can).
function Switch.Has(page) return LEADS[page] ~= nil end

-- The page the menu shows a module on (Quality of Life helpers that another page owns or that moved away included).
local function PageOf(id)
    local owner = P.QoLOwners.PageFor(id)
    if owner then return owner end
    if P.GameplayPage.Relocated(id) then return "gameplay" end
    if P.PlayerAurasPage.Relocated(id) then return P.PlayerAurasPage.page end
    return P.catalog[id].page or "suite_" .. id
end
local function Members(page)
    local ids = {}
    for _, id in ipairs(S.order) do
        if PageOf(id) == page then ids[#ids + 1] = id end
    end
    return ids
end

-- The ids the switch turned off; saved data, so only known module ids count.
local function OffList(page)
    local db = P.Suite.DB and P.Suite.DB.suite
    local all = db and db.pagesOff
    local list = type(all) == "table" and all[page]
    if type(list) ~= "table" then return nil end
    local ids = {}
    for _, id in ipairs(list) do
        if type(id) == "string" and P.catalog[id] then ids[#ids + 1] = id end
    end
    return ids
end
local function SetOffList(page, ids)
    local db = P.Suite.DB.suite
    if type(db.pagesOff) ~= "table" then db.pagesOff = {} end
    db.pagesOff[page] = ids
    if next(db.pagesOff) == nil then db.pagesOff = nil end
end

function Switch.On(page)
    local lead = LEADS[page]
    if lead then return P.Get(lead, "enabled") == true end
    if not OffList(page) then return true end
    for _, id in ipairs(Members(page)) do
        if P.Get(id, "enabled") == true then return true end
    end
    return false
end

-- One module's switch, with the edited mark and refusal line of the menu's own writes (Bridge.lua): a preset
-- repair keeps a module the player turned off off.
local function SetEnabled(id, on)
    local ok, why = S.Set(id, "enabled", on)
    P.feedback[id] = ok ~= true and why or nil
    if ok ~= true then return false end
    P.MarkEdited(id, { enabled = true })
    return true
end

-- A lead page turns its lead alone off and on: the other modules it shows stay as they are.
local function TurnOff(page, lead)
    if lead then return SetEnabled(lead, false) end
    local ids, done = {}, true
    for _, id in ipairs(Members(page)) do
        if P.Get(id, "enabled") == true then
            if SetEnabled(id, false) then ids[#ids + 1] = id else done = false end
        end
    end
    SetOffList(page, ids)
    return done
end
local function TurnOn(page, lead)
    if lead then return SetEnabled(lead, true) end
    for _, id in ipairs(OffList(page) or {}) do SetEnabled(id, true) end
    SetOffList(page, nil)
    return true
end

local RELOAD_KEY = "module-switch-reload"
local reloadPage

local function WithdrawReload()
    local hud = reloadPage == "suite_hud"
    reloadPage = nil
    local pending = P.HideQuestion(RELOAD_KEY)
    if hud then P.WithdrawHUDReload(RELOAD_KEY, pending) end
end

function Switch.Set(page, on)
    on = on == true
    if P.Combat() or not (P.Suite.DB and P.Suite.DB.suite) or not Switch.Has(page) or Switch.On(page) == on then
        return false
    end
    local lead, title = LEADS[page], Title(page)
    local done = P.WithHistory(P.SwitchStepLabel(title, on), "suite:" .. page .. ".module", function()
        if page == "suite_hud" then return P.WithHUDReload(on and TurnOn or TurnOff, page, not on and RELOAD_KEY) end
        if on then return TurnOn(page, lead) end
        return TurnOff(page, lead)
    end, "provider:MSUF_Suite")
    if done and not on then
        if reloadPage == "suite_hud" then WithdrawReload() end
        reloadPage = page
        P.Confirm(RELOAD_KEY, Tr("%s module is off. A reload unloads it completely. Reload now?"):format(Tr(title)), function()
            if P.Combat() then return end
            if not Switch.On(page) then ReloadUI()
            elseif page == "suite_hud" then
                reloadPage = nil
                P.WithdrawHUDReload(RELOAD_KEY, true)
            end
        end, Tr("Reload"), Tr("Not now"), page == "suite_hud")
    end
    P.Refresh()
    return done
end

------------------------------------------------------------------ control
-- The host switch at the big size, with "On" or "Off" in the track on the side away from the knob.
local function Build(parent, page)
    local label = Tr(Title(page))
    local control = W.SwitchAt(parent, label, 0, 0, nil, "LEFT")
    -- The host anchors a new switch at TOPLEFT: a caller's own corner on top of that would stretch the track.
    control:ClearAllPoints()
    control.text:SetWidth(P.EditorTopBar.TextWidth(label) + 2)
    local word = T.Font(control, "GameFontHighlightSmall", "", T.colors.text, "control")
    local paint = control.SetChecked
    control.SetChecked = function(self, checked)
        paint(self, checked)
        local color = checked and T.colors.title or T.colors.muted
        word:ClearAllPoints()
        word:SetPoint(checked and "LEFT" or "RIGHT", self, checked and "LEFT" or "RIGHT", checked and WORD_PAD or -WORD_PAD, 0)
        word:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        P.SetTranslatedText(word, Tr(checked and "On" or "Off"))
        -- A longer word ("Désactivé") would run over the knob: the knob and the track's color still tell the state.
        word:SetShown(word:GetStringWidth() <= TRACK_W - KNOB - KNOB_PAD - WORD_PAD - 4)
    end
    HM.SizeSwitch(control, TRACK_W, TRACK_H, KNOB, KNOB_PAD)
    return control
end

function Switch.Bind(ctx, parent, page, meta)
    local control = Build(parent, page)
    M.BindBoolWidget(ctx, control, function() return Switch.On(page) end,
        function(value) Switch.Set(page, value == true) end, meta)
    M.TrackRefresh(ctx, function() W.SetControlEnabled(control, not P.Combat()) end)
    return control
end

-- The px the switch and its label take in a row.
function Switch.Width(page) return P.EditorTopBar.TextWidth(Tr(Title(page))) + 2 + LABEL_GAP + TRACK_W end

------------------------------------------------------------------ off page
-- The lead page's other modules below the card, each with all its settings: a hosted tool as its rules and
-- actions, the Quality of Life helpers the page owns as Quality of Life draws them. Returns the y under them.
local function Hosted(ctx, page, y)
    local tools = {}
    for _, id in ipairs(Members(page)) do
        if id ~= LEADS[page] and not P.QoLOwners.PageFor(id) and P.Available(id) then tools[#tools + 1] = id end
    end
    if #tools == 0 and not P.QoLOwners.HasFeatures(page) then return y end
    local builder = W.PageBuilder(ctx, { topInset = -12 - y })
    for _, id in ipairs(tools) do
        local section = page .. "_" .. id .. "_module"
        P.RuleSection(ctx, builder, page, id, section, Tr(P.catalog[id].title or id), P.ModuleControls(id) or {}, {
            open = true,
            extra = function(body, top, width) return P.BuildNewToolActions(ctx, body, id, section, top, width) end })
    end
    P.QoLOwners.Build(ctx, builder, page)
    return builder.y
end

function Switch.OffCard(ctx, page)
    local width, title = math.max(240, (ctx.width or 720) - 32), Tr(Title(page))
    local head = P.Text(ctx.wrapper, "", 16, -20, width, T.colors.title, "editorSection")
    P.SetTranslatedText(head, Tr("%s module is off"):format(title))
    local line = P.Text(ctx.wrapper, "", 16, -54, width)
    P.SetTranslatedText(line, Tr("After a reload it no longer runs, so it costs nothing. Turn it on here."))
    -- The lead's own setting, so a search for its switch lands here while the page is off.
    local control = Switch.Bind(ctx, ctx.wrapper, page, LEADS[page] and P.Meta(page, LEADS[page], "enabled", "setting"))
    control:ClearAllPoints()
    local top = -54 - T.spacing.md - math.ceil(line:GetStringHeight() or 20)
    control:SetPoint("TOPLEFT", ctx.wrapper, "TOPLEFT", 16 + control.text:GetWidth() + LABEL_GAP, top)
    local bottom = top - TRACK_H - 2 * T.spacing.md
    if LEADS[page] then bottom = Hosted(ctx, page, bottom) end
    ctx:SetContentHeight(12 - bottom)
end

-- The on state each built page was made for: a change (the switch, Undo, a profile) rebuilds the open page and
-- marks the others for their next visit.
local built = {}
function Switch.Built(page)
    if Switch.Has(page) then built[page] = Switch.On(page) == true else built[page] = nil end
end
function Switch.WithdrawRestoredHUD()
    if reloadPage == "suite_hud" and Switch.On(reloadPage) then WithdrawReload() end
end
function Switch.RefreshShape()
    if P.Combat() then return end
    for page, on in pairs(built) do
        if Switch.On(page) ~= on then
            -- Returning to a cached view runs its refreshers without calling PageBuilder again.
            built[page] = not on
            local rebuilt = M.activeKey == page and M.RebuildPageKeepingScroll(page)
            if not rebuilt then
                built[page] = nil
                M.InvalidatePage(page)
            end
        end
    end
    if reloadPage then
        -- Undo can restore a page whose cached view has already been invalidated.
        local on = built[reloadPage]
        if on == nil then on = Switch.On(reloadPage) end
        if on then WithdrawReload() end
    end
end
P.RefreshModulePageShape = Switch.RefreshShape -- P.Refresh (Menu/Bridge.lua)
