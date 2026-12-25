-- A click on an element of the damage meter preview opens its part: the drawn settings panel and the parts list follow
-- the selection, whichever way the preview changed it (title bar, breakdown, timer, empty window, Screen view, the
-- selection bar, Shift-click). One pick paints the page once; repaints, the list and a closing page paint nothing
-- on top. Real MSUF 8.0 menu, real Suite, options and meter runtime (the sample window too), Retail and WoW Forever.
-- usage: lua suite_damage_meter_preview_click_contract.lua <root>
local root = assert(arg[1]):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()

local function OpenPage(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS" })
    local env, world = mw.env, mw.world
    world.widgets.Methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    local mouse = { x = 100, y = 100 }
    env.GetCursorPosition = function() return mouse.x, mouse.y end
    env.IsModifierKeyDown = function() return mouse.shift == true end
    env.IsShiftKeyDown, env.IsControlKeyDown = env.IsModifierKeyDown, function() return false end
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.GameTooltip.GetOwner = function() return nil end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    local empty = { combatSources = {}, maxAmount = 0, totalAmount = 0 }
    env.C_DamageMeter = { IsDamageMeterAvailable = function() return true end, GetAvailableCombatSessions = function() return {} end,
        GetCombatSessionFromType = function() return empty end, GetCombatSessionFromID = function() return empty end,
        GetSessionDurationSeconds = function() return 0 end, ResetAllCombatSessions = function() end }
    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    env.C_AddOns = { GetAddOnMetadata = function() end, GetNumAddOns = function() return 0 end,
        IsAddOnLoaded = function(name) local loaded = name ~= "EllesmereUIDamageMeters" return loaded, loaded end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end, GetAddOnEnableState = function() return 2 end,
        LoadAddOn = function(name)
            if name ~= "MSUF_Suite_DamageMeter" then return false, "MISSING" end
            Load("MSUF_Suite_Modules", {})
            Load(name, {})
            return true
        end }
    Load("MSUF_Suite", {})
    local Suite, P = env.MSUFSuite, {}
    assert(Suite.Database.Initialize(nil))
    Suite.Suite.Config("damageMeter").enabled = true
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    assert(mw.M.SelectPage("suite_damageMeter"))
    mw:RunTimers()
    return P, mw, mouse
end

local failures
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
end

local function Run(flavor)
    local P, mw, mouse = OpenPage(flavor)
    local mod = P.EditorRegistry.Modules().damageMeter
    local shell, preview = mod.nav.ui, assert(P.DamageMeterPreviewNav.preview, "no meter preview")
    assert(P.SetMany("damageMeter", { combatTime = true, timer = true, timerAnchor = 3, windowCount = 2 }))
    shell.body:SetSize(1400, 700)
    shell:Layout()
    mod.adapter.SetScope("w1")
    mw:RunTimers(200)
    local targets, screen, SelectPart = preview.targets, preview.screen, mod.nav.SelectPart
    assert(preview.win.menuPreview, "the sample is not the runtime's window")

    -- What the page draws, and how often it was painted since the last count.
    local paints, paint = 0, shell.Paint
    shell.Paint = function(...) paints = paints + 1 return paint(...) end
    local function Painted() local count = paints paints = 0 return count end
    local function Drawn() return shell.inspector.part.key end
    local function Marked()
        local keys = {}
        for key, row in pairs(shell.elementPanel.rowByKey) do if (row._selA or 0) > 0 then keys[#keys + 1] = key end end
        table.sort(keys)
        return table.concat(keys, " ")
    end
    local function Click(handle, button)
        for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick" }) do handle:GetScript(script)(handle, button or "LeftButton") end
        mw:RunTimers(50)
    end
    local function Expect(what, part, row, count)
        local painted = Painted()
        Check(Drawn() == part, ("%s: the settings show %s, not %s"):format(what, Drawn(), part))
        Check(Marked() == row, ("%s: the list marks '%s', not '%s'"):format(what, Marked(), row))
        Check(painted == count, ("%s: %d page paints, not %d"):format(what, painted, count))
    end
    local function FromIcons()
        SelectPart("icon", { show = true })
        mw:RunTimers(50)
        assert(Drawn() == "icon" and Marked() == "home:icons", "the parts list does not open a part")
        Painted()
    end

    FromIcons()
    Click(targets.header)
    Expect("title bar", "header", "header", 1)
    Click(targets.header)
    preview.paint()
    Expect("title bar again and a repaint", "header", "header", 0)
    Click(targets.body)
    Expect("empty window", "window", "home:window", 1)
    Click(targets.floatingTimer)
    Expect("docked timer", "floatingTimer", "floatingTimer", 1)
    preview.viewport._msuf2SelectionDeps.SelectHandle(preview.viewport, targets.title)
    Expect("element list of the selection bar", "title", "header", 1)
    Click(targets.body, "RightButton")
    Expect("right click", "window", "home:window", 1)
    preview.kit.opts.overlap.select(targets.title)
    Expect("choice between stacked elements", "title", "header", 1)
    SelectPart("bars", { show = true })
    Expect("parts list", "bars", "home:bars", 1)
    mod.adapter.SelectInPreview("window", "w1Y", shell)
    Expect("search hit in the Screen view", "window", "home:window", 1)
    SelectPart("bars", { show = true })
    preview.previewToolbar:ChooseView("window")
    Painted()
    preview.sample = "details"
    preview.paint()
    Click(targets.details)
    Expect("open breakdown", "details", "home:detailsClick", 1)
    preview.sample = nil
    preview.paint()

    -- A drag of an element that is not selected yet: its part opens with the press.
    FromIcons()
    local title = targets.title
    title:GetScript("OnMouseDown")(title, "LeftButton")
    mouse.x = 120
    title:GetScript("OnMouseUp")(title, "LeftButton")
    mouse.x = 100
    mw:RunTimers(50)
    Expect("drag", "title", "header", 1)

    -- The Screen view starts without a selection; its silhouettes select like the sample.
    FromIcons()
    preview.previewToolbar:ChooseView("screen")
    Expect("Screen view", "meter", "home:window", 1)
    Click(screen.window)
    Expect("window on the screen", "window", "home:window", 1)
    preview.previewToolbar:ChooseView("window")
    Painted()
    preview.previewToolbar:ChooseView("screen")
    preview.previewToolbar:ChooseView("window")
    Check(Painted() == 0, "a view switch without a selection painted the page")

    -- A part without an element gives way to the element picked after it, on the next tab too.
    FromIcons()
    SelectPart("windowShown")
    Expect("part without an element", "windowShown", "home:shown", 1)
    Click(targets.header)
    Expect("title bar after a part without an element", "header", "header", 1)
    mod.adapter.SetScope("w2")
    mw:RunTimers(50)
    Check(Drawn() == "header", "the next tab went back to the part picked before the element: " .. Drawn())
    mod.adapter.SetScope("w1")
    mw:RunTimers(50)

    -- Shift-click: the element that joins the group shows its part, the one that stays when it leaves again too.
    SelectPart("name", { show = true })
    Painted()
    mouse.shift = true
    Click(targets.rows[1].value)
    Expect("Shift-click", "value", "value", 1)
    Click(targets.rows[1].value)
    Expect("Shift-click on a member", "name", "name", 1)
    mouse.shift = nil

    -- Nested offsets move once with their parent. Two independent handles still move together.
    local function Move(first, second, rides, arrow)
        Click(targets.body)
        Click(first)
        mouse.shift = true
        Click(second)
        mouse.shift = nil
        assert(preview.kit:Grouped(first) and preview.kit:Grouped(second))
        local function X(handle) return P.Get("damageMeter", handle.offsetPrefix .. "X") end
        local a, b = X(first), X(second)
        if arrow then
            assert(preview.kit:Arrow(10, 0))
        else
            first:GetScript("OnMouseDown")(first, "LeftButton")
            mouse.x = 120
            first:GetScript("OnMouseUp")(first, "LeftButton")
            mouse.x = 100
        end
        mw:RunTimers(50)
        local delta = X(first) - a
        Check(delta ~= 0 and X(second) - b == (rides and 0 or delta), "group drift: " .. first.offsetPrefix .. " + " .. second.offsetPrefix)
    end
    local hits = targets.rows[1]
    Move(hits.barHit, hits.name, true, true)
    Move(hits.barHit, hits.value, true)
    Move(hits.barHit, hits.icon, true)
    Move(preview.buttonGroup, targets.buttons.reset, true)
    Move(hits.name, hits.value, false)

    -- The client sends OnHide to every element when the page closes: its settings are not painted for nothing.
    Click(targets.header)
    Painted()
    shell.ctx.wrapper:Hide()
    for _, handle in ipairs(preview.handles) do handle:GetScript("OnHide")(handle) end
    Check(preview.viewport._selectedHandle == nil and Painted() == 0, "closing the page painted it")
    for _, message in ipairs(mw.world.reported or {}) do Check(false, message) end
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    failures = {}
    Run(flavor)
    assert(#failures == 0, flavor .. ":\n" .. table.concat(failures, "\n"))
end
print("damage meter preview clicks: settings and list follow every pick, one paint per pick (Mainline, Forever)")
