local _, P = ...
local NS, S = P.NS, P.Suite
-- Blizzard disposal: neutralise, never destroy, once per session and out of
-- combat. Every protected mutation runs inside the restricted environment
-- (SecureHandlerExecute), so the OnShow/OnHide scripts it triggers on
-- Blizzard frames run untainted.
--  * MainActionBar stays in Blizzard's parent chain (Edit Mode anchoring and
--    the pet battle micro menu depend on it): alpha 0, mouse off, pager mouse
--    off, plus an OnShow post-hook that re-applies the alpha.
--  * MultiBar1-7 move under a permanently hidden, full-screen parent with
--    their events unregistered. They are never Hide()n: Hide on an Edit Mode
--    bar routes through protected SetShownBase.
--  * Reused action buttons move into suite headers; other Blizzard action
--    buttons stay under their bars and are hidden securely (statehidden).
--  * The shared broadcasters (ActionBarButtonEventsFrame, ActionBarActions
--    EventsFrame, range/usable watchers) are left untouched: reused Retail
--    buttons were registered by Blizzard, while new suite buttons never join
--    them. OverrideActionBar and ExtraActionButton1 also depend on them.
--  * StanceBar and PetActionBar move under the hidden parent but keep their
--    events: Blizzard keeps painting their buttons (secret-safe) after the
--    suite adopts those buttons into its own headers.
local AB = P.ActionBars
local M = AB.M
local Dispatch = S.Dispatch

local DISPOSE = [[
local hidden=self:GetFrameRef("hidden")
local i=1
local bar=self:GetFrameRef("bar1")
while bar do
    bar:SetParent(hidden)
    i=i+1
    bar=self:GetFrameRef("bar"..i)
end
i=1
local button=self:GetFrameRef("twin1")
while button do
    button:Hide()
    i=i+1
    button=self:GetFrameRef("twin"..i)
end
i=1
button=self:GetFrameRef("reuse"..i)
while button do
    local header=self:GetFrameRef("reuseHeader"..i)
    button:SetParent(header)
    -- Reserve a showgrid bit that Blizzard never clears (its reasons are
    -- 1/2/4). The suite's secure statehidden still decides empty/capped slots.
    local mask=button:GetAttribute("showgrid") or 0
    if floor(mask/8)%2==0 then button:SetAttribute("showgrid",mask+8) end
    button:SetAttribute("index",self:GetAttribute("reuseIndex"..i))
    button:SetAttribute("action",self:GetAttribute("reuseSlot"..i))
    button:SetAttribute("statehidden",nil)
    i=i+1
    button=self:GetFrameRef("reuse"..i)
end
local main=self:GetFrameRef("main")
if main then
    main:SetAlpha(0)
    main:EnableMouse(false)
end
]]

-- Moves Blizzard's stance/pet buttons into the suite header and applies the
-- per-button state computed out of combat ("want"..i): "show"; "idle" (inside
-- the count but empty: hidden without statehidden, so Blizzard's own
-- UpdateShownButtons can show it once it gets an action); "cap" (beyond the
-- count: statehidden keeps Blizzard from showing it). "grid"..i sets or
-- clears the showgrid reason bit 1 (Blizzard's CVAR reason) for pet slots.
local ADOPT = [[
local header=self:GetFrameRef("header")
local i=1
local button=self:GetFrameRef("button1")
while button do
    if button:GetParent()~=header then button:SetParent(header) end
    local grid=self:GetAttribute("grid"..i)
    if grid~=nil then
        local mask=button:GetAttribute("showgrid") or 0
        if (mask%2==1)~=grid then button:SetAttribute("showgrid",grid and mask+1 or mask-1) end
    end
    local want=self:GetAttribute("want"..i)
    if want=="show" then
        button:Show()
    elseif want=="idle" then
        button:SetAttribute("statehidden",nil)
        button:Hide(true)
    else
        button:Hide()
    end
    i=i+1
    button=self:GetFrameRef("button"..i)
end
]]

local function Unmouse(frame)
    if frame and not NS.Safety.IsForbidden(frame) and not frame:IsProtected() then
        frame:EnableMouse(false)
    end
end

-- MainActionBar can be re-shown by Blizzard (vehicle exit, pet battles).
-- Alpha writes are allowed in combat; its protected mouse flag is only
-- re-asserted out of combat.
local function Reassert()
    local main = AB.Frame("MainActionBar")
    if not AB.disposed or not main then return end
    main:SetAlpha(0)
    local pager = main.ActionBarPageNumber
    if pager then
        Unmouse(pager.UpButton)
        Unmouse(pager.DownButton)
    end
    Unmouse(main.Selection)
end

-- Reads what Blizzard currently shows, for the first-enable import. Must run
-- before disposal moves the bars.
function AB.ReadBlizzard()
    local toggles = { GetActionBarToggles() }
    local state = {}
    local BAR = AB.ENUM.BAR
    for index = 1, AB.BAR_COUNT do
        local frame
        if index <= BAR.LAST_NATIVE then
            frame = AB.Frame(AB.NATIVE_BARS[index])
        elseif index == BAR.STANCE then
            frame = AB.Frame("StanceBar")
        elseif index == BAR.PET then
            frame = AB.Frame("PetActionBar")
        end
        local entry = { frame = frame }
        if index >= BAR.FIRST_NATIVE and index <= BAR.LAST_NATIVE then entry.toggle = toggles[index - 1] end
        state[index] = entry
    end
    return state
end

-- Visible buttons keep the suite plan through their restricted hide wrap.
-- Under a hidden header native Hide is silent, so only that case needs the
-- coalesced grid repair. Alpha-only mouseover hiding still counts as visible.
local suiteBarOf = {}
local function AfterBlizzardPlanHook(blizzardBar)
    local bar = suiteBarOf[blizzardBar]
    if not bar or not M.active or bar.header:IsVisible() then return end
    -- Restricted Hide marks statehidden. A native SetShown(false) under a
    -- hidden parent is silent and leaves that marker alone. Only a child
    -- Blizzard actually hid against the suite plan needs a secure repair.
    for i = 1, #bar.buttons do
        local button = bar.buttons[i].button
        local shown = button:IsShown()
        if not S.Public(shown) then return Dispatch(AB.Regrid, bar) end
        if not shown then
            local hidden = button:GetAttribute("statehidden")
            if not S.Public(hidden) or not hidden then
                Dispatch(AB.Regrid, bar)
                return
            end
        end
    end
end
local function ReassertHook() Dispatch(Reassert) end

local function ObservePlan(bar, target)
    if not target or not target.native then return end
    suiteBarOf[bar] = target
    hooksecurefunc(bar, "UpdateShownButtons", AfterBlizzardPlanHook)
end

-- Blizzard's plan shows only buttons without statehidden, which every suite
-- hide sets (a restricted Hide), so only its hides can disagree with the
-- suite: one beyond Blizzard's icon count. When a reused button itself (not
-- its header) was hidden without statehidden, the suite's plan decides in
-- the restricted environment, also in combat (SecureHandlers.lua
-- Wrapped_ShowHide: the post-body runs after Blizzard's own OnHide).
local KEEP_PRE = [[if not self:IsShown() then return nil, true end]]
local KEEP_POST = [[
if self:GetAttribute("statehidden") then return end
local bar=self:GetParent()
local action=self:GetAttribute("action")
local show=action and (self:GetAttribute("index") or 1)<=(bar:GetAttribute("count") or 12)
if show and not bar:GetAttribute("showempty") and (bar:GetAttribute("gridmask") or 0)<2 and not HasAction(action)
    and self:GetAttribute("type")~="click" then show=false end
if show then self:Show() end
]]

-- Bars 2-8 and the stance and pet bars go under the hidden parent. Bars
-- 2-8 lose their events; the reused buttons keep their restricted hide wrap.
local function DisposeBars(control)
    local bars = 0
    for index = 2, 8 do
        local bar = AB.Frame(AB.NATIVE_BARS[index])
        if bar then
            bars = bars + 1
            SecureHandlerSetFrameRef(control, "bar" .. bars, bar)
            bar:UnregisterAllEvents()
            ObservePlan(bar, AB.bars[index])
        end
    end
    for _, name in ipairs({ "StanceBar", "PetActionBar" }) do
        local bar = AB.Frame(name)
        if bar then
            bars = bars + 1
            SecureHandlerSetFrameRef(control, "bar" .. bars, bar)
        end
    end
end

-- Reused buttons move into the suite headers; the other Blizzard action
-- buttons (twins) are hidden securely and lose their events.
local function DisposeButtons(control)
    local twins, reused = 0, 0
    for index = 1, 8 do
        for i = 1, AB.BUTTONS do
            local button = AB.Frame(AB.NATIVE_BUTTONS[index] .. i)
            if button then
                local target = AB.bars[index]
                if target and target.native then
                    reused = reused + 1
                    -- Blizzard's `bar` field stays (its readers: UpdateAction,
                    -- proc alert art, tooltip anchor); the OnHide wrap keeps
                    -- the suite's plan. Every reused button carries a
                    -- flyoutDirection attribute (Bars.lua), so Blizzard's
                    -- flyout never asks the hidden bar for a direction.
                    SecureHandlerWrapScript(button, "OnHide", target.header, KEEP_PRE, KEEP_POST)
                    -- The wraps reveal Suite slots in combat, then let Blizzard perform the drag.
                    SecureHandlerWrapScript(button, "OnDragStart", AB.grid, AB.SNIPPET.NATIVE_DRAG)
                    SecureHandlerWrapScript(button, "OnReceiveDrag", AB.grid, AB.SNIPPET.NATIVE_RECEIVE)
                    button:SetAttribute("_childupdate-grid", AB.SNIPPET.NATIVE_BUTTON)
                    SecureHandlerSetFrameRef(control, "reuse" .. reused, button)
                    SecureHandlerSetFrameRef(control, "reuseHeader" .. reused, target.header)
                    control:SetAttribute("reuseIndex" .. reused, i)
                    control:SetAttribute("reuseSlot" .. reused, target.buttons[i].slot)
                else
                    twins = twins + 1
                    SecureHandlerSetFrameRef(control, "twin" .. twins, button)
                    button:UnregisterAllEvents()
                end
            end
        end
    end
end

function AB.Dispose()
    if AB.disposed then return true end
    if NS.IsCombatLocked() then return false end
    local control = S.CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    local hidden = S.CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
    hidden:SetAllPoints(UIParent)
    hidden:Hide()
    AB.hidden, AB.control = hidden, control
    SecureHandlerSetFrameRef(control, "hidden", hidden)
    DisposeBars(control)
    DisposeButtons(control)
    local main = AB.Frame("MainActionBar")
    if main then
        ObservePlan(main, AB.bars[1])
        SecureHandlerSetFrameRef(control, "main", main)
    end
    SecureHandlerExecute(control, DISPOSE)
    AB.disposed = true
    if main then
        Reassert()
        main:HookScript("OnShow", ReassertHook)
        -- The vehicle leave button (taxis, unskinned vehicles) is parented
        -- to the invisible main bar. It is not protected; move it only when
        -- that causes no show/hide transition, else on a later refresh.
        AB.ReparentLeaveButton()
    end
    return true
end

function AB.ReparentLeaveButton()
    local leave, main = AB.Frame("MainMenuBarVehicleLeaveButton"), AB.Frame("MainActionBar")
    if AB.leaveMoved or not leave or not main or NS.IsCombatLocked() or leave:IsProtected() then return end
    if leave:GetParent() ~= main then
        AB.leaveMoved = true
        return
    end
    if leave:IsShown() and not main:IsVisible() then return end
    leave:SetParent(UIParent)
    AB.leaveMoved = true
end

local function PetHasAction(i)
    return GetPetActionInfo(i) ~= nil
end

-- Empty stance slots are passive Suite textures; no native action button is
-- forced visible, so an unknown form can never become a clickable action.
function AB.LayoutStanceSlots(bar, count, size, columns, rows, rowCount, step)
    local config, style = M.config, AB.style
    local forms = GetNumShapeshiftForms()
    forms = S.Finite(forms) and forms or 0
    local slots = bar.emptySlots or {}
    bar.emptySlots = slots
    for i = 1, #bar.buttons do
        local shown = config[bar.key.ShowEmpty] and i > forms and i <= count
        local slot = slots[i]
        if shown then
            -- The first layout of a session runs before the first style pass
            -- (Controller Refresh: ApplyLayout, then ApplyStyle), so the style
            -- is built on demand here; StyleAll reuses it afterwards.
            style = style or AB.BuildStyle()
            if not slot then
                slot = S.CreateTexture(bar.header, nil, "BACKGROUND")
                slots[i] = slot
            end
            local col, row = AB.Cell(i - 1, columns, rows, rowCount, config[bar.key.Vertical], config[bar.key.Start])
            slot:ClearAllPoints()
            slot:SetPoint("TOPLEFT", bar.header, "TOPLEFT", col * step, -row * step)
            slot:SetSize(size, size)
            AB.StyleStanceSlot(bar, slot, style)
            slot:Show()
        elseif slot then
            slot:Hide()
        end
    end
end

-- Adopts Blizzard's stance (11) or pet (12) buttons into the suite header
-- and sets which of them are shown. Blizzard's own UpdateShownButtons honours
-- statehidden (set by the secure Hide) and the showgrid bit afterwards.
function AB.Adopt(index)
    local bar = AB.bars[index]
    if not bar or NS.IsCombatLocked() or not AB.control then return false end
    local control, config = AB.control, M.config
    local PET = AB.ENUM.BAR.PET
    local prefix = index == AB.ENUM.BAR.STANCE and "StanceButton" or "PetActionButton"
    if not bar.adopted then
        for i = 1, 10 do
            local button = AB.Frame(prefix .. i)
            if not button then break end
            local rec = {
                button = button, bar = bar, index = i, owned = false,
                command = AB.COMMANDS[index] .. i, name = prefix .. i,
            }
            AB.records[button] = rec
            bar.buttons[i] = rec
            AB.adopted[#AB.adopted + 1] = rec
        end
        bar.adopted = true
    end
    local count = AB.Count(bar, config)
    if index == AB.ENUM.BAR.STANCE then count = math.min(count, GetNumShapeshiftForms()) end
    local showEmpty = config[bar.key.ShowEmpty] and true or false
    SecureHandlerSetFrameRef(control, "header", bar.header)
    for i = 1, 10 do
        local rec = bar.buttons[i]
        if rec then
            SecureHandlerSetFrameRef(control, "button" .. i, rec.button)
            local want = "cap"
            if i <= count then
                want = "show"
                if index == PET and not showEmpty and not PetHasAction(i) then want = "idle" end
            end
            control:SetAttribute("want" .. i, want)
            if index == PET then
                control:SetAttribute("grid" .. i, i <= count and showEmpty)
            else
                control:SetAttribute("grid" .. i, nil)
            end
        else
            -- The snippet walks references until the first gap.
            control:SetAttribute("frameref-button" .. i, nil)
        end
    end
    SecureHandlerExecute(control, ADOPT)
    return true
end

-- Opens Blizzard's Quick Keybind mode through the restricted environment.
-- Its OnShow reveals every Blizzard grid; run insecurely it would taint
-- MainActionBar's grid state and block a later combat Show.
local keybindHooked, keybindSettings, keybindPending, keybindExit
local keybindSettingsHooks = {}
local function ClearKeybindReturn()
    keybindPending = nil
    if keybindExit then keybindExit:UnregisterEvent("PLAYER_REGEN_ENABLED") end
end
local function CloseKeybindReturn()
    if NS.IsCombatLocked() then return end
    local settings = keybindPending
    ClearKeybindReturn()
    if settings and settings:IsShown() then HideUIPanel(settings) end
end
local function QuickKeybindHidden()
    local settings = keybindSettings
    keybindSettings = nil
    if not settings or not settings:IsShown() then return end
    keybindPending = settings
    if NS.IsCombatLocked() then
        keybindExit:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        CloseKeybindReturn()
    end
end
-- Native OnHide opens SettingsPanel even for a Suite entry. Let its binding
-- and grid cleanup finish, then close only that return panel. HideUIPanel
-- also clears panel-manager occupancy; SettingsPanel:Close opens GameMenu.
local function PrepareKeybindReturn(frame)
    if keybindHooked ~= frame then
        frame:HookScript("OnHide", QuickKeybindHidden)
        keybindHooked = frame
    end
    if frame:IsShown() then return end
    ClearKeybindReturn()
    local settings = AB.Frame("SettingsPanel")
    keybindSettings = settings and not settings:IsShown() and settings or nil
    if not keybindSettings then return end
    if not keybindExit then
        keybindExit = S.CreateFrame("Frame", nil, UIParent)
        keybindExit:SetScript("OnEvent", CloseKeybindReturn)
    end
    if not keybindSettingsHooks[settings] then
        settings:HookScript("OnHide", ClearKeybindReturn)
        keybindSettingsHooks[settings] = true
    end
end
local OPEN_QUICK_KEYBIND = [[
local frame=self:GetFrameRef("quickkeybind")
if frame then frame:Show() end
]]
function S.OpenQuickKeybind()
    local frame = AB.Frame("QuickKeybindFrame")
    if not frame or NS.IsCombatLocked() then return false end
    local control = AB.control
    if not control then
        control = S.CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        AB.control = control
    end
    PrepareKeybindReturn(frame)
    SecureHandlerSetFrameRef(control, "quickkeybind", frame)
    SecureHandlerExecute(control, OPEN_QUICK_KEYBIND)
    return true
end
