local _, P = ...
local NS, S = P.NS, P.Suite
-- Lifecycle, first-enable import, per-setting refresh work, Edit Mode
-- movers. The controller calls Enable/Refresh/Disable out of combat only;
-- runtime events do run in combat and never touch protected state there.
local AB = P.ActionBars
local M = AB.M
local Public = S.Public
local Dispatch = S.Dispatch
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
AB.RELOAD_MESSAGE = "Reload the UI to restore Blizzard's action bars"

local Finite = S.Finite
local ENUM = AB.ENUM
local BAR, VIS = ENUM.BAR, ENUM.VISIBILITY

-- Test the resulting Suite grid, whose button sizes can differ from Blizzard.
local function ImportFits(values, index, x, y, width, height)
    local config, keys = S.Config("actionbars"), AB.KEYS[index]
    local count, rows = values[keys.Buttons] or config[keys.Buttons], values[keys.Rows] or config[keys.Rows]
    local vertical = values[keys.Vertical]
    if vertical == nil then vertical = config[keys.Vertical] end
    local columns, gridRows = AB.Grid(count, rows, vertical)
    local gap = values[keys.Spacing] or config[keys.Spacing]
    local size, spacing, buttonHeight, rowStep = AB.ButtonMetrics(config, keys, index <= BAR.LAST_ACTION, gap)
    local barWidth, barHeight = columns * size + (columns - 1) * spacing, buttonHeight + (gridRows - 1) * rowStep
    return math.abs(x) + barWidth / 2 <= width / 2 and math.abs(y) + barHeight / 2 <= height / 2
end

-- Position (as a CENTER offset) and grid of a shown Blizzard bar.
local function ImportGeometry(values, index, frame)
    local keys = AB.KEYS[index]
    local x, y = frame:GetCenter()
    local scale, root = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Finite(x) and Finite(y) and Finite(scale) and scale > 0 and Finite(root) and root > 0
        and Finite(width) and width > 0 and Finite(height) and height > 0) then return end
    values[keys.Point] = ENUM.POINT.CENTER
    values[keys.X] = floor((x * scale / root - width / 2) * 10 + .5) / 10
    values[keys.Y] = floor((y * scale / root - height / 2) * 10 + .5) / 10
    if index <= BAR.LAST_NATIVE then
        local rows, shown, horizontal = frame.numRows, frame.numButtonsShowable, frame.isHorizontal
        if Finite(rows) and Finite(shown) and Public(horizontal) and type(horizontal) == "boolean" then
            shown, rows = min(max(floor(shown), 1), 12), min(max(floor(rows), 1), 12)
            values[keys.Buttons] = shown
            values[keys.Vertical] = not horizontal
            -- Blizzard's horizontal bars grow up from the bottom row.
            values[keys.Start] = horizontal and ENUM.START.BOTTOM_LEFT or ENUM.START.TOP_LEFT
            -- Blizzard counts columns for vertical bars; the suite counts rows.
            values[keys.Rows] = horizontal and rows or ceil(shown / rows)
        end
        local padding = frame.buttonPadding
        if Finite(padding) then values[keys.Spacing] = min(max(floor(padding + .5), -10), 20) end
    end
    if not ImportFits(values, index, values[keys.X], values[keys.Y], width, height) then
        values[keys.X], values[keys.Y] = 0, 0
    end
end

-- Import Blizzard positions and grids without copying visibility. The suite's
-- first-enable mouseover defaults must apply even to hidden Blizzard bars.
function AB.BuildImport(state)
    local values = { imported = true }
    for index = 1, AB.BAR_COUNT do
        local entry = state[index]
        local frame = entry and entry.frame
        if AB.Available(index) then
            local keys = AB.KEYS[index]
            values[keys.Point], values[keys.X], values[keys.Y] = ENUM.POINT.CENTER, 0, 0
            local shown = frame ~= nil and frame:IsShown() == true
            if index >= BAR.FIRST_NATIVE and index <= BAR.LAST_NATIVE and entry and entry.toggle ~= nil then
                shown = entry.toggle == true
            end
            if frame and shown then ImportGeometry(values, index, frame) end
        end
    end
    return values
end

-- Settings are written after the current apply finished (S.SetMany re-runs
-- Refresh); a combat start in between retries on the next refresh.
local captureConfig, captureGeneration, captureRetry, captureValues = nil, 0, nil, nil
local function SyncCapture(config)
    if captureConfig == config then return end
    captureConfig, captureRetry, captureValues = config, nil, nil
    captureGeneration = captureGeneration + 1
    AB.importQueued = nil
end

local function QueueImport(values)
    SyncCapture(M.config)
    captureGeneration = captureGeneration + 1
    local config, generation = M.config, captureGeneration
    AB.importQueued, captureValues = generation, values
    local function Write()
        if AB.importQueued ~= generation or captureGeneration ~= generation then return end
        if not M.active or M.config ~= config or S.Config("actionbars") ~= config or config.imported then
            AB.importQueued = nil
            return
        end
        if NS.InCombat() then
            captureRetry = Write
            S.Queue("actionbars")
            return
        end
        AB.importQueued, captureValues = nil, nil
        S.SetMany("actionbars", values)
    end
    C_Timer.After(0, Write)
end

-- An explicit recovery wins over the deferred first-enable position capture,
-- even when the bar was already centered before the click.
function S.KeepActionBarPosition(index)
    SyncCapture(S.Config("actionbars"))
    local keys = AB.KEYS[index]
    if captureValues and keys then
        captureValues[keys.Point], captureValues[keys.X], captureValues[keys.Y] = nil, nil, nil
    end
end

------------------------------------------------------------------ settings work
-- Refresh runs on every setting change, slider ticks included. It compares
-- each setting with the value the bars were last built with and runs only
-- the work that setting needs.
-- Global work:
--  style    rebuild the look, restyle every button     curves  cooldown curves
--  events   optional listeners (range, proc glows)     native  Blizzard's reused buttons
--  repaint  every suite button (range checks, glows)   paging  bar 1 driver and key routing
--  state, count, cooldown, tint   one paint walk       alpha   mouseover opacity
--  drag     drag reveal                                visible every bar's visibility
--  panels   spellbook/macro reveal                     assist  recommendation rings
-- Bar work: layout (geometry, grid, background), style (that bar's buttons),
-- visible (driver, opacity, header mouse), paint (its filled buttons); a bar
-- setting's events flag asks for the global listener sync.
local GLOBAL_WORK = {}
local function Global(keys, work)
    for i = 1, #keys do GLOBAL_WORK[keys[i]] = work end
end
Global({ "iconZoom", "borderSize", "borderColor", "borderClassColor", "slotColor", "slotAlpha", "highlightStyle",
    "pushedStyle", "interactionColor", "interactionClassColor", "swipeColor", "swipeAlpha", "cooldownNumbers",
    "rechargeNumbers", "font", "fontOutline", "fontRendering", "fontShadow", "fontShadowOpacity",
    "fontShadowDistance", "keybindColor", "macroColor", "countColor", "cooldownColor" }, { style = true })
Global({ "borderArt", "borderScale", "borderExpansion", "iconSkin" }, { style = true })
Global({ "mediaBorder", "mediaBorderSize", "mediaBorderPadding" }, { style = true })
Global({ "styleSpecialButtons", "hideSpecialArtwork", "specialKeybind", "specialKeybindSize", "specialCooldownSize" }, { extras = true })
for _, prefix in ipairs({ "keybind", "macro", "count", "cooldown" }) do
    local key = prefix .. "Font"
    Global({ key .. "Override", key, key .. "Outline", key .. "Rendering", key .. "Shadow",
        key .. "ShadowOpacity", key .. "ShadowDistance" }, { style = true })
end
Global({ "shortKeybinds" }, { keys = true })
Global({ "buttonShape" }, { style = true, allLayout = true, allGeometry = true })
-- Endcaps and bar background borders wear the resolved border color too.
Global({ "borderColor", "borderClassColor" }, { style = true, allLayout = true })
Global({ "assistStyle", "assistColor", "assistAlpha", "assistExpansion", "assistX", "assistY" }, { assist = true })
Global({ "showOnPanels" }, { panels = true })
Global({ "rangeColor", "usableColor", "noPowerColor", "unusableColor" }, { style = true, tint = true })
Global({ "castHighlight" }, { state = true, native = true })
Global({ "castAnimations", "pressRipple", "cooldownReadyFlash" }, { style = true })
Global({ "hideEmptyCharges" }, { count = true, native = true })
Global({ "desaturateCooldown", "cooldownAlpha" }, { curves = true, cooldown = true, native = true })
Global({ "spellCosts" }, { style = true, repaint = true, native = true })
Global({ "spellCostSize", "spellCostColor" }, { style = true })
Global({ "rangeColoring" }, { events = true, repaint = true, native = true })
Global({ "rangeIndicator" }, { style = true, tint = true, native = true })
Global({ "procGlow" }, { style = true, events = true, repaint = true, native = true })
Global({ "mouseoverShowAll" }, { visible = true, alpha = true })
for _, suffix in ipairs(NS.ActionBarVisibilitySuffixes) do
    Global({ "global" .. suffix }, { visible = true })
end
Global({ "pageArrows", "pageArrowSide" }, { allLayout = true })
Global({ "showOnDrag" }, { drag = true })
Global({ "flyoutArrow", "flyoutArrowSize", "flyoutArrowStyle" }, { flyoutMarkerAppearance = true })
Global({ "flyoutStackCounts", "flyoutSpellCounts", "flyoutButtonScale" }, { flyoutAppearance = true })
-- Masque takes or returns the Suite-made buttons, then the style pass runs.
Global({ "masque" }, { style = true, masque = true })
Global({ "disableFormPaging", "disableMoonkinPaging", "disableSkyridingPaging", "pageShift", "pageCtrl",
    "pageAlt", "pageFriendly", "pageHostile" }, { paging = true })

-- ResumeVisibility is only read when a bar is switched back on (the switch
-- writes Visibility too), and Tooltip when the mouse enters a button, so
-- neither needs work of its own.
local BAR_WORK = {
    Layer = { layout = true },
    Buttons = { layout = true, paint = true, visible = true },
    Size = { layout = true, style = true },
    HeightPercent = { layout = true, style = true },
    RoundButtons = { layout = true, style = true },
    ClickThrough = { layout = true, visible = true },
    Visibility = { visible = true },
    -- "Custom conditions" parts: only the bar's driver string changes.
    CondCombine = { visible = true },
    CondCombat = { visible = true },
    CondMounted = { visible = true },
    CondTarget = { visible = true },
    CondMouseover = { visible = true },
    UseGlobalVisibility = { visible = true },
    CondFocus = { visible = true },
    CondFlying = { visible = true },
    CondGroup = { visible = true },
    CondCasting = { visible = true },
    CondSkyriding = { visible = true },
    CondInstance = { visible = true },
    CondHousing = { visible = true },
    -- Custom paging text: every bar's page claims can move (Paging.lua).
    Paging = { pageText = true, visible = true },
    HideGamepad = { visible = true, events = true },
    GroupOnly = { visible = true },
    ResumeVisibility = {},
    Tooltip = {},
    Alpha = { visible = true },
    FadeAlpha = { visible = true },
    FadeDuration = { visible = true },
    FlyoutDirection = { layout = true },
}
for _, suffix in ipairs({ "Rows", "Spacing", "Vertical", "Start", "ShowEmpty", "Point", "X", "Y", "Background",
    "LeftEndcap", "LeftEndcapSize", "LeftEndcapX", "LeftEndcapY", "RightEndcap", "RightEndcapSize", "RightEndcapX", "RightEndcapY",
    "BackgroundShape", "BackgroundColor", "BackgroundAlpha", "BackgroundPadding", "BackgroundPaddingX", "BackgroundPaddingY", "BackgroundX",
    "BackgroundY", "BackgroundBorder" }) do
    BAR_WORK[suffix] = { layout = true }
end
for _, suffix in ipairs({ "Keybind", "KeybindSize", "Macro", "MacroSize", "CountSize", "CooldownSize", "CooldownAutoSize",
    "KeybindPoint", "KeybindX", "KeybindY", "MacroPoint", "MacroX", "MacroY", "CountPoint", "CountX", "CountY", "CooldownPoint",
    "CooldownX", "CooldownY" }) do
    BAR_WORK[suffix] = { style = true }
end

-- Settings without runtime work; any other setting nobody listed above
-- rebuilds everything (a per-bar one: everything of its bar), so a new
-- setting is never silently ignored.
-- parkedSetup holds the other WoW version's bars (ProfileClients.lua) and
-- profileKeybinds is retired: data only.
-- uiShape works through the shapes it resolves to (Collect compares them).
local NO_WORK = { enabled = true, imported = true, look = true, pickupModifier = true, autoAddSpells = true,
    parkedSetup = true, profileKeybinds = true, uiShape = true }
local FULL = {
    style = true, curves = true, events = true, native = true, repaint = true, paging = true, alpha = true,
    drag = true, visible = true, panels = true, assist = true, masque = true,
}
local FULL_BAR = { layout = true, style = true, visible = true, paint = true }
AB.BAR_WORK, AB.GLOBAL_WORK = BAR_WORK, GLOBAL_WORK

-- Every watched setting as parallel arrays: key, work, bar index (0: global).
local WATCH_KEYS, WATCH_WORK, WATCH_BAR = {}, {}, {}
local function Watch(key, work, index)
    local n = #WATCH_KEYS + 1
    WATCH_KEYS[n], WATCH_WORK[n], WATCH_BAR[n] = key, work, index
end
local barKeys = {}
for index = 1, AB.BAR_COUNT do
    for suffix, work in pairs(BAR_WORK) do
        local key = AB.KEYS[index][suffix]
        Watch(key, work, index)
        barKeys[key] = true
    end
end
for key, rule in pairs(S.catalog.actionbars.rules) do
    if not barKeys[key] and not NO_WORK[key] then
        if rule.bar then Watch(key, FULL_BAR, rule.bar) else Watch(key, GLOBAL_WORK[key] or FULL, 0) end
    end
end

local applied = {}       -- setting -> value the bars were last built with
local work = {}          -- global work of the running refresh
local barWork = {}       -- bar index -> work of the running refresh
for index = 1, AB.BAR_COUNT do barWork[index] = {} end
local rebuild = true     -- the next refresh builds everything (activation)
local appliedUnit, appliedEditMode
local pickupModifiers = { [2] = "SHIFT", [3] = "CTRL", [4] = "ALT", [5] = "NONE" }

-- PICKUPACTION belongs to Blizzard and also affects its action bars. An
-- explicit Suite choice updates that setting once; the default leaves it alone.
local function ApplyPickupModifier(config)
    local wanted = pickupModifiers[config.pickupModifier]
    if wanted and GetModifiedClick("PICKUPACTION") ~= wanted then
        SetModifiedClick("PICKUPACTION", wanted)
    end
end

local function Merge(into, from)
    for flag in pairs(from) do into[flag] = true end
end

-- Recovery is owned by the module context and survives reloads, including
-- startup with this optional addon disabled.
local function ApplyAutoAdd(config)
    local choice = config.autoAddSpells
    if choice ~= 2 and choice ~= 3 then
        S.RestoreCVar("actionbars", "AutoPushSpellToActionBar")
        return
    end
    M.context:CVar("AutoPushSpellToActionBar", choice == 2 and "1" or "0")
end

-- STYLE > Shapes changes no setting of the bars: a new button or background shape restyles or lays them out.
local function CollectShapes(shape)
    if applied.__shape ~= shape then
        if (applied.__shape == "RECTANGLE") ~= (shape == "RECTANGLE") then
            work.allLayout, work.allGeometry = true, true
        end
        applied.__shape = shape
        work.style = true
    end
    local panel = NS.ActionBarPanelShape()
    if applied.__panel ~= panel then
        applied.__panel = panel
        for index = 1, AB.BAR_COUNT do barWork[index].layout = true end
    end
end

-- A bar off by its own or the shared Never releases the pages it owns.
local function CollectPages(config)
    for index = 1, AB.BAR_COUNT do
        local off = NS.ActionBarVisibilityMode(config, index) == VIS.NEVER
        if applied[index] ~= off then
            applied[index], work.paging = off, true
            barWork[index].visible = true
            if index == BAR.INDEPENDENT then work.events = true end
        end
    end
end

local function Collect(config)
    local all = rebuild
    for i = 1, #WATCH_KEYS do
        local key = WATCH_KEYS[i]
        local value, previous = config[key], applied[key]
        if all or previous ~= value then
            applied[key] = value
            local index, flags = WATCH_BAR[i], WATCH_WORK[i]
            Merge(index == 0 and work or barWork[index], flags)
            -- The optional listeners are global work, also for a bar's rule.
            if flags.events or key == AB.KEYS[AB.ENUM.BAR.INDEPENDENT].Visibility then work.events = true end
            if config.pressRipple and index ~= 0 and (key == AB.KEYS[index].Buttons or key == AB.KEYS[index].Visibility) then
                barWork[index].style = true
            end
            if flags.pageText then work.paging = true end
        end
    end
    if all then
        Merge(work, FULL)
        for index = 1, AB.BAR_COUNT do Merge(barWork[index], FULL_BAR) end
    end
    local fontPath, fontRevision = S.ResolveFont(config.font) or S.GlobalFontPath(), S.FontRevision
    if applied.__fontPath ~= fontPath or applied.__fontRevision ~= fontRevision then
        applied.__fontPath, applied.__fontRevision = fontPath, fontRevision
        work.style = true
    end
    -- MSUF's icon skin follows the choice and MSUF's default skin
    -- (HostBridge.IconSkinLook keeps one table per look until MSUF reports
    -- a change), so a new look restyles every button; a recompiled look with
    -- the same signature paints the same pixels and restyles nothing.
    local shape = AB.ButtonShape(config)
    local hasMedia = config.mediaBorder and config.mediaBorder ~= "" and AB.ResolveMediaBorder(config.mediaBorder) ~= nil
    local skinAllowed = config.borderSize > 0 and not hasMedia
    local skin, was = skinAllowed and NS.HostBridge.IconSkinLook(config.iconSkin, shape) or nil, applied.__skin
    if was ~= skin then
        applied.__skin = skin
        if (skin and skin.signature) ~= (was and was.signature) then work.style = true end
    end
    CollectShapes(shape)
    CollectPages(config)
    if AB.roundSkinActive then
        local circle = skinAllowed and NS.HostBridge.IconSkinLook(config.iconSkin, "CIRCLE") or nil
        if (circle and circle.signature) ~= AB.roundSkinSignature then work.style = true end
    end
    -- A new pixel grid moves and restyles every bar.
    local unit = S.PixelUnit()
    if unit ~= appliedUnit then
        appliedUnit = unit
        for index = 1, AB.BAR_COUNT do
            barWork[index].layout, barWork[index].style = true, true
        end
    end
    -- MSUF Edit Mode forces every bar (except Never) visible at full alpha.
    local editMode = S.editMode == true
    if editMode ~= appliedEditMode then
        appliedEditMode = editMode
        work.visible = true
    end
    -- The stance bar follows the class's forms (FormsChanged in Events.lua).
    local stance = AB.bars[11]
    local forms, formCount = AB.HasForms()
    if stance and (stance.forms ~= forms or stance.formCount ~= formCount or stance.count ~= AB.Count(stance, config)) then
        barWork[11].layout, barWork[11].visible = true, true
    end
end

local lastWidth, lastHeight
local function ApplyLayout()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local fit = width ~= lastWidth or height ~= lastHeight
    lastWidth, lastHeight = width, height
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and (work.allGeometry or barWork[index].layout) then
            if index >= BAR.STANCE then AB.Adopt(index) end
            AB.LayoutBar(bar)
            AB.SyncHoverSensorLayer(bar)
            fit = true
            if index == BAR.STANCE then bar.forms, bar.formCount = AB.HasForms() end
        end
        if barWork[index].visible then fit = true end
    end
    if fit then AB.FitBars() end
end

local function ApplyStyle()
    local any = work.style
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and barWork[index].style then
            bar.styleGen = bar.styleGen + 1
            any = true
        end
    end
    if any then
        AB.StyleAll(work.style)
        AB.ConfigureRangeTint()
    end
end

-- Paint walks a setting can ask for (Flush.lua dirty kinds).
local PAINT_WALKS = { "state", "count", "cooldown", "tint" }
local visibleBars = {}
local function ApplyVisibilityWork()
    if work.visible or AB.gamepadVisibilityPending then
        AB.gamepadVisibilityPending = nil
        AB.ApplyVisibility()
        return
    end
    local any = false
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and barWork[index].visible then
            visibleBars[bar] = true
            any = true
        end
    end
    if any then AB.ApplyVisibility(visibleBars) end
    for bar in pairs(visibleBars) do visibleBars[bar] = nil end
    if work.alpha then AB.UpdateAllAlpha() end
end

local function ApplyPaint()
    if not AB.dispatching then
        AB.dispatching = true
        AB.StartDispatcher()
        return
    end
    if work.events then AB.SyncOptionalEvents() end
    if work.repaint then
        AB.MarkAll()
        return
    end
    for i = 1, #PAINT_WALKS do
        local kind = PAINT_WALKS[i]
        if work[kind] then AB.Mark(kind) end
    end
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and barWork[index].paint then AB.MarkBar(bar) end
    end
end

local function AnyBarWork(flag)
    for index = 1, AB.BAR_COUNT do
        if barWork[index][flag] then return true end
    end
    return false
end

-- Masque reskins a bar's buttons after its look or geometry changed.
local function MasqueReskin(index)
    return work.style or work.allGeometry or barWork[index].layout or barWork[index].style or false
end

local function ClearWork()
    for flag in pairs(work) do work[flag] = nil end
    for index = 1, AB.BAR_COUNT do
        local set = barWork[index]
        for flag in pairs(set) do set[flag] = nil end
    end
end

-- The cooldown manager caches the key texts these bars give it
-- (S.ActionBarsBindingForSpell). Their answers change when the bars start
-- or stop and with the paging settings (form pages).
local function BindingsChanged()
    EventRegistry:TriggerEvent("MSUFSuite.ActionBars.BindingsChanged")
end

function M:Enable()
    -- MSUF's default icon skin changed: Refresh compares the look again.
    NS.HostBridge.WatchIconSkins("actionbars", true)
    AB.ResolveAPI()
    AB.Build()
    local state = not self.config.imported and AB.ReadBlizzard() or nil
    local import = state and AB.BuildImport(state)
    AB.Dispose()
    AB.HookNativePresses()
    S.states.actionbars.reloadRequired = nil
    if import and not AB.importQueued then QueueImport(import) end
    rebuild = true
    self:Refresh()
    AB.Virtual.Start(self.context)
    AB.StartSnapshots(self.context)
    AB.Flyouts.Start()
end

function M:Refresh()
    local config = self.config
    SyncCapture(config)
    if NS.IsCombatLocked() then
        S.Queue("actionbars")
        return
    end
    ApplyPickupModifier(config)
    ApplyAutoAdd(config)
    if captureRetry then
        local retry = captureRetry
        captureRetry = nil
        C_Timer.After(0, retry)
    end
    if not config.imported and not AB.importQueued then QueueImport(AB.BuildImport(AB.ReadBlizzard())) end
    AB.ReparentLeaveButton()
    Collect(config)
    if work.curves then AB.UpdateCurves() end
    ApplyLayout()
    ApplyStyle()
    if work.flyoutMarkerAppearance then AB.Flyouts.RefreshMarkerAppearance() end
    -- Flyouts are drawn at their launcher's size before a fight
    -- (FlyoutFrames.lua); a bar's size changes with its style work.
    if work.flyoutAppearance or work.allGeometry or AnyBarWork("style") then
        AB.FlyoutFrames.RefreshAppearance()
    elseif work.style then
        AB.FlyoutFrames.RefreshStyle()
    end
    if work.extras or work.style or rebuild or AB.specialPending then
        AB.specialEpoch = (AB.specialEpoch or 0) + 1
        AB.SyncSpecialButtons()
    end
    if work.keys then
        AB.Painter.AllKeyTexts()
        BindingsChanged()
    end
    if work.masque or AB.Masque.Active() then AB.Masque.Sync(MasqueReskin) end
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and (work.allLayout or barWork[index].layout) then AB.LayoutDecorations(bar) end
    end
    if work.native then AB.RefreshNative() end
    if work.paging then AB.ApplyPaging() end
    ApplyVisibilityWork()
    if work.panels then AB.SyncPanelReveal() end
    -- Rings follow the assist settings, the button look and bar sizes.
    if work.assist or work.style or AnyBarWork("style") then AB.SyncAssistedDecoration() end
    AB.UpdateClickAttributes()
    ApplyPaint()
    if work.paging then
        AB.UpdateRouting()
        BindingsChanged()
    end
    if work.style or work.masque or AnyBarWork("style") or AnyBarWork("layout") then
        EventRegistry:TriggerEvent("MSUFSuite.ActionBars.StyleChanged")
    end
    if work.drag or AB.dragPending then AB.ApplyDrag() end
    ClearWork()
    rebuild = false
end

-- Edit Mode only forces enabled bars visible at full alpha and shows the empty grid.
-- Skip CVar, Masque, click-attribute and full paint walks on enter/exit.
function M:OnEditModeChanged()
    if NS.IsCombatLocked() then
        S.Queue("actionbars")
        return false
    end
    local editMode = S.editMode == true
    if editMode == appliedEditMode then return end
    appliedEditMode = editMode
    AB.ApplyVisibility(nil, true)
end

-- Blizzard's bars cannot be rebuilt at runtime: the suite bars hide, their
-- drivers and override bindings go, and a reload restores Blizzard's bars.
-- A later enable in the same session reuses every frame. Each release step
-- runs isolated (Dispatch), as Context:Release does: one that raises is
-- reported and every later step still runs.
function M:Disable()
    if NS.CombatGate then NS.CombatGate.Cancel("actionbars:regen") end
    Dispatch(AB.StopSpecialButtons)
    Dispatch(S.RestoreCVar, "actionbars", "AutoPushSpellToActionBar")
    Dispatch(AB.Masque.Release)
    Dispatch(AB.StopSnapshots)
    Dispatch(AB.FlyoutEdit.Stop)
    Dispatch(AB.Flyouts.Stop)
    Dispatch(AB.Virtual.Stop, self.context)
    Dispatch(AB.StopAssist)
    Dispatch(AB.StopDispatcher)
    AB.dispatching = nil
    Dispatch(AB.StopPaging)
    Dispatch(AB.StopVisibility)
    Dispatch(AB.ClearRouting)
    SyncCapture(nil)
    for key in pairs(applied) do applied[key] = nil end
    rebuild, appliedUnit, appliedEditMode = true, nil, nil
    if AB.disposed then S.states.actionbars.reloadRequired = AB.RELOAD_MESSAGE end
    NS.HostBridge.WatchIconSkins("actionbars", false)
    Dispatch(BindingsChanged)
end

------------------------------------------------------------------ movers
local function NumberControl(id, key)
    local rule = S.catalog.actionbars.rules[key]
    return {
        id = id, label = S.Text(rule.label), kind = "number", min = rule.min, max = rule.max, step = 1,
        get = function() return S.Config("actionbars")[key] end,
        set = function(value) return S.Set("actionbars", key, value) end,
    }
end

-- A one-column bar stays one column when its button count changes here.
local function ButtonCountControl(keys)
    local control = NumberControl("buttons", keys.Buttons)
    control.set = function(value)
        local config = S.Config("actionbars")
        local count = config[keys.Buttons]
        if config[keys.Rows] >= count and (count > 1 or config[keys.Vertical]) then
            return S.SetMany("actionbars", { [keys.Buttons] = value, [keys.Rows] = value })
        end
        return S.Set("actionbars", keys.Buttons, value)
    end
    return control
end

-- The popup exposes one-click row and column layouts. A custom Rows value
-- remains available for grids; neither orientation button is selected then.
local function OrientationControl(keys, vertical)
    return {
        id = vertical and "vertical" or "horizontal",
        label = S.Text(vertical and "Vertical" or "Horizontal"),
        kind = "toggle",
        get = function()
            local config = S.Config("actionbars")
            if config[keys.Buttons] == 1 then return config[keys.Vertical] == vertical end
            return vertical and config[keys.Rows] >= config[keys.Buttons] or not vertical and config[keys.Rows] == 1
        end,
        set = function(on)
            if not on then return false end
            local config = S.Config("actionbars")
            return S.SetMany("actionbars", { [keys.Vertical] = vertical, [keys.Rows] = vertical and config[keys.Buttons] or 1 })
        end,
    }
end

-- Mouseover on/off keeps the combat part of the current mode; a bar on
-- Custom conditions switches its own mouseover condition instead.
local function MouseoverControl(keys, index)
    local key, custom = keys.Visibility, keys.CondMouseover
    return {
        id = "mouseover", label = S.Text("Show on mouseover"), kind = "toggle",
        get = function()
            local config = S.Config("actionbars")
            local mode = NS.ActionBarVisibilityMode(config, index)
            if mode == VIS.CUSTOM then return config[NS.ActionBarVisibilityPrefix(config, index) .. "CondMouseover"] == true end
            return mode == VIS.MOUSEOVER or mode == VIS.MOUSEOVER_OR_COMBAT
        end,
        set = function(on)
            local config = S.Config("actionbars")
            local mode = NS.ActionBarVisibilityMode(config, index)
            local values = NS.ActionBarLocalVisibility(config, index)
            if mode == VIS.CUSTOM then
                values[custom] = on == true
                return S.SetMany("actionbars", values)
            end
            local value
            if on then
                value = (mode == VIS.COMBAT or mode == VIS.MOUSEOVER_OR_COMBAT) and VIS.MOUSEOVER_OR_COMBAT or VIS.MOUSEOVER
            else
                value = mode == VIS.MOUSEOVER_OR_COMBAT and VIS.COMBAT or mode == VIS.MOUSEOVER and VIS.ALWAYS or mode
            end
            values[key] = value
            return S.SetMany("actionbars", values)
        end,
    }
end

-- One mover spec per bar, built on first use and kept: the controller asks
-- for movers after every refresh.
local movers = {}
local function Mover(index)
    local keys = AB.KEYS[index]
    local history = { keys.Buttons, keys.Rows, keys.Size, keys.Spacing, keys.Vertical, keys.UseGlobalVisibility }
    for _, suffix in ipairs(NS.ActionBarVisibilitySuffixes) do history[#history + 1] = keys[suffix] end
    return {
        label = NS.ActionBarTitles[index],
        openSettings = function() return NS.Menu.OpenActionBar(index) end,
        getFrame = function()
            local bar = AB.bars[index]
            return bar and bar.header
        end,
        xKey = keys.X, yKey = keys.Y, pointKey = keys.Point,
        point = function() return NS.ActionBarAnchorPoints[S.Config("actionbars")[keys.Point]] or "CENTER" end,
        isEnabled = function()
            return AB.Available(index) and NS.ActionBarVisibilityMode(S.Config("actionbars"), index) ~= VIS.NEVER
                and (index ~= BAR.STANCE or AB.HasForms())
        end,
        order = 100 + index,
        extraControls = {
            ButtonCountControl(keys), NumberControl("rows", keys.Rows), NumberControl("size", keys.Size),
            NumberControl("spacing", keys.Spacing), OrientationControl(keys, false), OrientationControl(keys, true),
            MouseoverControl(keys, index),
        },
        historyKeys = history,
    }
end

function M:RegisterMovers()
    for index = 1, AB.BAR_COUNT do
        if AB.bars[index] then
            movers[index] = movers[index] or Mover(index)
            S.RegisterOwnedMover("actionbars", "bar" .. index, movers[index])
        end
    end
end
