local _, P = ...
local NS, S = P.NS, P.Suite
-- Action bars. Bars 1-10 use suite-owned SecureHandlerStateTemplate headers.
-- On Retail, bars 2-8 reuse Blizzard's existing action buttons so their
-- native painter is the only painter for those slots. Bar 1 keeps the suite
-- buttons for custom combat paging; bars 9/10 have no native counterparts.
-- That pair is the combination Blizzard's own flyout code supports: the
-- template supplies the visual regions and the secure flyout plumbing, but
-- not ActionBarActionButtonMixin, so no suite button ever joins Blizzard's
-- broadcaster lists or runs Blizzard's paint code under suite taint. The
-- suite paints every region itself (Paint.lua). Bars 11/12 adopt Blizzard's
-- stance and pet buttons, which Blizzard keeps painting untainted.
-- ActionBars/*.lua share this table. Loading touches nothing in the client:
-- frames exist only after the module is first enabled.
local AB = { M = {}, SNIPPET = {}, bars = {}, records = {}, owned = {}, adopted = {} }
P.ActionBars = AB
-- The named choice values and bar numbers (Core/Catalog/ActionBars.lua).
AB.ENUM = NS.ActionBarEnum
-- Read-only views of module state for the contract tests; nothing in the
-- addon calls them.
AB.Diagnostics = {}
local M = AB.M
S.Install("actionbars", M)
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local BAR_COUNT, BUTTONS = NS.ActionBarCount, 12
AB.BAR_COUNT, AB.BUTTONS = BAR_COUNT, BUTTONS
local BAR, START, FLYOUT = AB.ENUM.BAR, AB.ENUM.START, AB.ENUM.FLYOUT
-- Both clients ship Blizzard's action buttons for bars 1-8.
AB.nativeReuse = true

-- Slot of button 1 per owned bar; bar 1 pages from slot 1.
AB.FIRST_SLOT = NS.ActionBarFirstSlots
-- Binding command prefix per bar. Bars 9/10 have no Blizzard counterpart.
AB.COMMANDS = NS.ActionBarCommands
-- Blizzard bar and button prefix replaced by bars 1-8.
AB.NATIVE_BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
    "MultiBar5", "MultiBar6", "MultiBar7" }
AB.NATIVE_BUTTONS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }

-- Setting names per bar, built once so hot paths never concatenate keys.
-- Every per-bar catalog rule has its suffix here (the action bar contract
-- checks it against Core/Catalog/ActionBars.lua).
local SUFFIXES = { "Visibility", "CondCombine", "CondCombat", "CondMounted", "CondTarget", "CondMouseover", "Paging",
    "UseGlobalVisibility", "CondFocus", "CondFlying", "CondGroup", "CondCasting", "CondSkyriding", "CondInstance", "CondHousing",
    "HideGamepad", "GroupOnly", "ResumeVisibility", "Layer",
    "Alpha", "FadeAlpha", "FadeDuration", "Buttons", "Rows", "Size", "RoundButtons", "HeightPercent", "Spacing", "Vertical", "Start", "ShowEmpty",
    "FlyoutDirection", "ClickThrough", "Tooltip", "Point", "X", "Y", "Keybind", "KeybindSize", "Macro", "MacroSize", "CountSize",
    "CooldownSize", "CooldownAutoSize", "KeybindPoint", "KeybindX", "KeybindY", "MacroPoint", "MacroX", "MacroY", "CountPoint", "CountX",
    "CountY", "CooldownPoint", "CooldownX", "CooldownY",
    "LeftEndcap", "LeftEndcapSize", "LeftEndcapX", "LeftEndcapY", "RightEndcap", "RightEndcapSize", "RightEndcapX", "RightEndcapY",
    "Background", "BackgroundShape", "BackgroundColor", "BackgroundAlpha", "BackgroundPadding", "BackgroundPaddingX", "BackgroundPaddingY",
    "BackgroundX", "BackgroundY", "BackgroundBorder" }
AB.KEYS = {}
for i = 1, BAR_COUNT do
    local keys = {}
    for _, suffix in ipairs(SUFFIXES) do keys[suffix] = "bar" .. i .. suffix end
    AB.KEYS[i] = keys
end

function AB.Frame(name)
    local frame = _G[name]
    if frame and not NS.Safety.IsForbidden(frame) then return frame end
end

-- Whether a bar exists on this client. Retail and Forever ship all eight
-- Blizzard action bars, so only the stance and pet bars are checked.
function AB.Available(index)
    if type(index) ~= "number" or index < 1 or index > BAR_COUNT or index ~= floor(index) then return false end
    if index == BAR.STANCE then return AB.Frame("StanceBar") ~= nil and AB.Frame("StanceButton1") ~= nil end
    if index == BAR.PET then return AB.Frame("PetActionBar") ~= nil and AB.Frame("PetActionButton1") ~= nil end
    return true
end
S.ActionBarAvailable = AB.Available

-- Read-only preview seam: the secure attribute reflects custom/form paging
-- immediately, before the deferred painter has cached the new slot.
function S.ActionBarPreviewSlot(index, ordinal)
    local bar = M.active and AB.bars[index]
    local rec = bar and bar.buttons[ordinal]
    if rec and rec.owned and not rec.virtual then
        local slot = rec.button:GetAttribute("action")
        if S.Public(slot) and type(slot) == "number" then return slot end
        return rec.slot
    end
end

-- Read-only preview seam: the color setting a bar's button paints its icon
-- with now (range or usability, from the paint's own cache); nil while the
-- bars are off or the cache holds no state (a reused Blizzard button paints
-- its own usability and drops the cache with each update).
function S.ActionBarPreviewTint(index, ordinal)
    local bar = M.active and AB.bars[index]
    local rec = bar and bar.buttons[ordinal]
    if not (rec and rec.owned) then return nil end
    return rec.outOfRange and "rangeColor" or rec.usable and AB.TINT_KEYS[rec.usable] or nil
end

-- The cost a bar's button shows now; nothing while costs are off.
function S.ActionBarPreviewCost(index, ordinal)
    local bar = M.active and AB.showCosts and AB.bars[index]
    local rec = bar and bar.buttons[ordinal]
    return rec and rec.costValue or ""
end

-- Reads the existing marker and direction for the Flyouts tab only.
function S.ActionBarPreviewFlyout(index)
    local bar = M.active and AB.bars[index]
    local rec = bar and bar.owned and bar.buttons[1]
    local direction = rec and rec.button:GetAttribute("flyoutDirection")
    if not S.Public(direction) or type(direction) ~= "string" then return end
    for i = 1, bar.count or 0 do
        if bar.buttons[i].flyoutMarkerShown then return direction, i end
    end
    return direction
end

-- Layout contract shared with the menu preview. n buttons, R = clamp(rows).
-- Rows first: perRow = ceil(n/R), rows = ceil(n/perRow). Columns first:
-- perColumn = R, columns = ceil(n/R), rows = min(R, n).
function AB.Grid(n, rows, vertical)
    n = max(1, floor(n))
    local r = min(max(floor(rows), 1), n)
    if vertical then return ceil(n / r), min(r, n), r end
    local per = ceil(n / r)
    return per, ceil(n / per), r
end
-- Cell of 0-based button i. Row 0 is the top row and column 0 the left
-- column for "Top left"; a right corner mirrors the columns, a bottom corner
-- the rows.
function AB.Cell(i, columns, rows, r, vertical, start)
    local col, row
    if vertical then
        row, col = i % r, floor(i / r)
    else
        col, row = i % columns, floor(i / columns)
    end
    if start == START.TOP_RIGHT or start == START.BOTTOM_RIGHT then col = columns - 1 - col end
    if start == START.BOTTOM_LEFT or start == START.BOTTOM_RIGHT then row = rows - 1 - row end
    return col, row
end

-- Rounds UI units to whole physical pixels at the root scale (S.PixelUnit,
-- Surfaces.lua: nil while unreadable).
function AB.Snap(value)
    local unit = S.PixelUnit()
    if not unit then return value end
    return floor(value / unit + .5) * unit
end

-- Stance buttons follow the class's forms; everything else the setting.
function AB.Count(bar, config)
    local n = config[bar.key.Buttons]
    if bar.index == BAR.STANCE and not config[bar.key.ShowEmpty] then
        local forms = GetNumShapeshiftForms()
        n = min(n, S.Public(forms) and type(forms) == "number" and forms or 0)
    end
    return n
end

-- Restricted snippets. Button visibility: inside the button count, and
-- filled unless empty slots are shown or a drag reveal bit (2 and up) is
-- set. An addon that runs its own click on an empty slot (GSE sequences)
-- fills it, too. Press-and-hold follows the spell and keeps its value when
-- the action identity is unreadable, so empower casts never flip mid-fight.
AB.SNIPPET.NATIVE_BUTTON = [[
local bar=self:GetParent()
local action=self:GetAttribute("action")
local show=action and (self:GetAttribute("index") or 1)<=(bar:GetAttribute("count") or 12)
if show and not bar:GetAttribute("showempty") and (bar:GetAttribute("gridmask") or 0)<2 and not HasAction(action)
    and self:GetAttribute("type")~="click" then show=false end
if show then self:Show() else self:Hide() end
]]
AB.SNIPPET.BUTTON = AB.SNIPPET.NATIVE_BUTTON .. [[
if not SecureCmdOptionParse("[combat] 1") then
    local receiver=action and HasAction(action) or nil
    if self:GetAttribute("ping-receiver")~=receiver then self:SetAttribute("ping-receiver",receiver) end
end
if action and IsPressHoldReleaseSpell then
    local kind,id=GetActionInfo(action)
    local hold
    if kind=="spell" and id then hold=IsPressHoldReleaseSpell(id) and true or false elseif kind then hold=false end
    if hold~=nil and self:GetAttribute("pressAndHoldAction")~=hold then self:SetAttribute("pressAndHoldAction",hold) end
end
]]
-- Each protected header owns the visibility decision, including combat
-- transitions. A sibling sensor can still receive motion while it is hidden.
AB.SNIPPET.VIS = [[
local vis=self:GetAttribute("state-vis")
local forced=self:GetAttribute("forceshow")
local sensor=self:GetFrameRef("hoverSensor")
local shared=self:GetAttribute("msuf-sharehover") and self:GetFrameRef("hoverGroup")
local watch=sensor and self:GetAttribute("msuf-watchhover") and not forced and (vis=="fade" or vis=="context")
if sensor then
    self:UnregisterAutoHide()
    if watch then sensor:Show() else sensor:Hide() end
end
if vis=="hide" and not forced then
    self:Hide()
elseif not watch or vis~="fade" or not self:GetAttribute("msuf-hidehover") then
    if self:GetAttribute("msuf-hidehover-grid") then self:ChildUpdate("grid") end
    self:Show()
elseif not shared then
    self:RunAttribute("msuf-hover",sensor:IsUnderMouse(),true)
end
if shared then shared:RunAttribute("msuf-share",true) end
]]
-- Grid controller: sets or clears one reveal bit on every owned bar. The
-- restricted environment has no bit library, so bits use division.
AB.SNIPPET.REVEAL = [[
local bit,on=...
for i=1,10 do
    local bar=self:GetFrameRef("bar"..i)
    if bar then
        local mask=bar:GetAttribute("gridmask") or 0
        if (floor(mask/bit)%2==1)~=on then
            bar:SetAttribute("gridmask",on and mask+bit or mask-bit)
            bar:ChildUpdate("grid")
        end
    end
end
]]
-- Mouse clicks act on release like Blizzard's buttons; key clicks (routed
-- with the "Keybind" button) follow ActionButtonUseKeyDown. Press-and-hold
-- spells still start on the press through SecureActionButton_OnClick.
AB.SNIPPET.CLICK_MODE = [[
local key=button=="Keybind"
local wanted=key and control:GetAttribute("keydown") and true or false
if self:GetAttribute("useOnKeyDown")~=wanted then self:SetAttribute("useOnKeyDown",wanted) end
]]
AB.SNIPPET.CLICK = AB.SNIPPET.CLICK_MODE .. [[if key then return "LeftButton" end]]
-- Pickups mirror Blizzard's rule (unlocked bars or the pickup modifier)
-- and reveal empty slots on every owned bar, also in combat.
AB.SNIPPET.NATIVE_DRAG = [[
local action=self:GetAttribute("action")
local pickup=action and (control:GetAttribute("unlocked") or IsModifiedClick("PICKUPACTION")) and HasAction(action)
if pickup then
    control:RunAttribute("msuf-reveal",4,true)
end
]]
AB.SNIPPET.DRAG = AB.SNIPPET.NATIVE_DRAG .. [[
if not pickup then return false end
if SecureCmdOptionParse("[combat] 1") then return "action",action end
]]
-- Drops place the cursor into the slot. Dropping on an empty slot ends the
-- drag, so the reveal clears; the target itself stays shown for its action.
AB.SNIPPET.NATIVE_RECEIVE = [[
local action=self:GetAttribute("action")
if kind and action and not HasAction(action) then
    control:RunAttribute("msuf-reveal",4,false)
    self:Show()
end
]]
AB.SNIPPET.RECEIVE = AB.SNIPPET.NATIVE_RECEIVE .. [[
if kind and action then return "action",action end
]]
-- Re-runs BUTTON on every button of one header.
AB.SNIPPET.GRID = [[self:ChildUpdate("grid")]]

-- Runs a snippet against a header out of combat, so any Blizzard script a
-- secure Show/Hide/SetParent triggers runs untainted.
function AB.Execute(frame, body)
    if not frame or NS.IsCombatLocked() then return false end
    SecureHandlerExecute(frame, body)
    return true
end

-- NewHeader records the header before it hooks it; Events.lua defines the handler.
local function HeaderAttribute(header, name, value)
    AB.OnHeaderAttribute(AB.headers[header], name, value)
end

local function NewHeader(index)
    local header = S.CreateFrame("Frame", "MSUFSuiteBar" .. index, UIParent, "SecureHandlerStateTemplate")
    header:SetFrameStrata("MEDIUM")
    header:SetSize(1, 1)
    header:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    header:SetAttribute("_onstate-vis", AB.SNIPPET.VIS)
    local background = S.CreateTexture(header, nil, "BACKGROUND", nil, -8)
    background:Hide()
    local native = AB.nativeReuse and index >= BAR.MAIN and index <= BAR.LAST_NATIVE
    if native then
        for i = 1, BUTTONS do
            if not AB.Frame(AB.NATIVE_BUTTONS[index] .. i) then
                native = false
                break
            end
        end
    end
    -- styleGen: bumped by this bar's style settings (Style.lua skips buttons
    -- whose look is current).
    local bar = {
        index = index, header = header, buttons = {}, filled = {}, background = background, key = AB.KEYS[index],
        owned = index <= BAR.LAST_ACTION, native = native, styleGen = 0,
    }
    if native then header:SetAttribute("actionpage", math.floor((AB.FIRST_SLOT[index] - 1) / 12) + 1) end
    AB.headers = AB.headers or {}
    AB.headers[header] = bar
    -- Insecure post-hook: learns page and visibility changes the restricted
    -- handlers make in combat. It only paints and never touches attributes.
    header:HookScript("OnAttributeChanged", HeaderAttribute)
    -- Published last: AB.Build resumes a cut build at the first bar or button that is missing here.
    AB.bars[index] = bar
    return bar
end

-- Every owned button record: by button, in its bar and in AB.owned.
local function Own(rec)
    AB.records[rec.button] = rec
    rec.bar.buttons[rec.index] = rec
    AB.owned[#AB.owned + 1] = rec
    return rec
end

-- PickupAny cannot pass the copy flag. Outside combat the secure drag
-- wrapper delegates to this handler after checking the pickup modifier.
local function DragSlot(button)
    if M.active and not NS.InCombat() then PickupAction(button:GetAttribute("action"), IsAnyIconSelectorPopupFrameShown()) end
end

local function HasButtonAction(button)
    local rec = M.active and AB.records[button]
    if not rec then return false end
    if rec.virtual then return rec.virtualAction ~= nil end
    local filled = C_ActionBar.HasAction(rec.slot)
    return S.Public(filled) and filled == true
end

-- PingableType_ActionButtonMixin queries these on demand. A macro needs
-- resolving here because Suite buttons do not own Blizzard's .action field.
local function PingInfo(button)
    local rec = M.active and AB.records[button]
    if not rec then return end
    local kind, id, sub
    if rec.virtual then
        local action = rec.virtualAction
        if not action then return end
        kind, id = action.kind, action.id
        if kind == "macro" then kind, id = "spell", AB.VirtualPaint.Spell(action) end
    else
        kind, id, sub = GetActionInfo(rec.slot)
        if not S.Public(kind) or not S.Public(sub) then return end
        if kind == "macro" and sub == "spell" and C_ActionBar.IsMacroActionWithShowTooltip then
            local shown = C_ActionBar.IsMacroActionWithShowTooltip(rec.slot)
            if S.Public(shown) and shown then kind = "spell" end
        end
    end
    if (kind == "spell" or kind == "item") and S.Finite(id) then return { actionType = kind, id = id } end
end

local function NewButton(bar, index)
    local name = "MSUFSuiteBar" .. bar.index .. "Button" .. index
    local firstSlot = AB.FIRST_SLOT[bar.index]
    local slot = firstSlot and firstSlot + index - 1
    if bar.native then
        local button = AB.Frame(AB.NATIVE_BUTTONS[bar.index] .. index)
        return Own({
            button = button, bar = bar, index = index, slot = slot, base = slot, name = button:GetName(),
            owned = true, native = true, command = AB.COMMANDS[bar.index] .. index,
        })
    end
    local button = S.CreateFrame("CheckButton", name, bar.header, "ActionButtonTemplate, SecureActionButtonTemplate")
    button.UpdateTooltip = AB.UpdateButtonTooltip
    button.HasAction, button.GetActionButtonInfo = HasButtonAction, PingInfo
    button:SetAttribute("checkselfcast", true)
    button:SetAttribute("checkfocuscast", true)
    button:SetAttribute("index", index)
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:RegisterForDrag("LeftButton", "RightButton")
    local rec = {
        button = button, bar = bar, index = index, slot = slot, base = slot, name = name,
        owned = true, virtual = bar.index == BAR.INDEPENDENT, command = AB.COMMANDS[bar.index] .. index,
    }
    if rec.virtual then
        AB.Virtual.Setup(rec)
    else
        button:SetAttribute("checkmouseovercast", true)
        button:SetAttribute("type", "action")
        button:SetAttribute("typerelease", "actionrelease")
        button:SetAttribute("action", slot)
        button:SetAttribute("_childupdate-grid", AB.SNIPPET.BUTTON)
        SecureHandlerWrapScript(button, "OnClick", AB.grid, AB.SNIPPET.CLICK)
        button:SetScript("OnDragStart", DragSlot)
        SecureHandlerWrapScript(button, "OnDragStart", AB.grid, AB.SNIPPET.DRAG)
        SecureHandlerWrapScript(button, "OnReceiveDrag", AB.grid, AB.SNIPPET.RECEIVE)
    end
    -- Owned only once complete: a cut build makes this button again instead of keeping a half-set one.
    return Own(rec)
end

-- Creates every suite frame once per session (out of combat, on enable). A
-- build the client cut ("script ran too long") resumes at its first missing frame.
function AB.Build()
    if AB.built then return end
    local grid = AB.grid
    if not grid then
        grid = S.CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        grid:SetAttribute("msuf-reveal", AB.SNIPPET.REVEAL)
        AB.grid = grid
    end
    for index = 1, 10 do
        if AB.Available(index) then
            local bar = AB.bars[index] or NewHeader(index)
            SecureHandlerSetFrameRef(grid, "bar" .. index, bar.header)
            for i = #bar.buttons + 1, BUTTONS do NewButton(bar, i) end
        end
    end
    for index = 11, 12 do
        if AB.Available(index) and not AB.bars[index] then
            NewHeader(index)
        end
    end
    AB.built = true
end

-- The flyoutDirection attribute of each explicit choice (Blizzard's
-- ActionButton:UpdateFlyout reads the same four words).
local FLYOUT_ATTRIBUTE = { [FLYOUT.UP] = "UP", [FLYOUT.DOWN] = "DOWN", [FLYOUT.LEFT] = "LEFT", [FLYOUT.RIGHT] = "RIGHT" }

-- Automatic opens toward the middle of the screen, across the bar's short side.
local function AutomaticFlyout(header, columns, rows)
    local x, y = header:GetCenter()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (S.Public(x) and S.Public(y) and S.Public(width) and S.Public(height))
        or type(x) ~= "number" or type(y) ~= "number" then
        return columns >= rows and "UP" or "LEFT"
    end
    if columns >= rows then return y > height / 2 and "DOWN" or "UP" end
    return x > width / 2 and "LEFT" or "RIGHT"
end

-- Called from the out-of-combat layout pass. Never persist a screen fit.
function AB.FitBars()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if not sw or not sh or sw <= 0 or sh <= 0 then return end
    for i = 1, BAR_COUNT do
        local bar = AB.bars[i]
        if bar and bar.screenBox then
            bar.screenBox.on = NS.ActionBarVisibilityMode(M.config, i) ~= AB.ENUM.VISIBILITY.NEVER
        end
    end
    NS.FitActionBars(AB.bars, sw, sh, 5)
    for i = 1, BAR_COUNT do
        local bar = AB.bars[i]
        local box = bar and bar.screenBox
        if box and box.on then
            local x, y = box.x, box.y
            if box.moved then x, y = box.left - box.baseX, box.bottom - box.baseY end
            if box.liveX ~= x or box.liveY ~= y then
                bar.header:ClearAllPoints()
                bar.header:SetPoint(box.point, UIParent, box.point, x, y)
                box.liveX, box.liveY = x, y
            end
        end
    end
end

function AB.ButtonMetrics(config, keys, action, spacing)
    local percent = action and not config[keys.RoundButtons] and NS.ActionBarButtonShape(config.buttonShape) == "RECTANGLE"
        and config[keys.HeightPercent] or 100
    return NS.ActionBarButtonMetrics(config[keys.Size], spacing, percent, S.PixelUnit())
end

local function PlaceBarHeader(bar, columns, rows, size, height, spacing, rowStep)
    local config, keys, header = M.config, bar.key, bar.header
    local box = bar.screenBox or {}
    bar.screenBox = box
    box.w, box.h = columns * size + (columns - 1) * spacing, height + (rows - 1) * rowStep
    box.point = NS.ActionBarAnchorPoints[config[keys.Point]] or "CENTER"
    box.x, box.y = AB.Snap(config[keys.X]), AB.Snap(config[keys.Y])
    box.liveX, box.liveY = box.x, box.y
    header:SetSize(box.w, box.h)
    header:ClearAllPoints()
    header:SetPoint(box.point, UIParent, box.point, box.x, box.y)
end

-- Positions a bar and its buttons from the layout contract. Protected
-- geometry: callers run it out of combat only.
function AB.LayoutBar(bar)
    local config, keys, header = M.config, bar.key, bar.header
    local layer = config[keys.Layer]
    local restored = S.ApplyOwnedLayer(header, layer)
    for i = 1, #bar.buttons do
        S.ApplyOwnedChildLayer(bar.buttons[i].button, header, layer, 1, restored)
    end
    local count = AB.Count(bar, config)
    local vertical, start = config[keys.Vertical], config[keys.Start]
    local columns, rows, r = AB.Grid(max(count, 1), config[keys.Rows], vertical)
    local size, spacing, height, rowStep = AB.ButtonMetrics(config, keys, bar.owned, config[keys.Spacing])
    local step = size + spacing
    PlaceBarHeader(bar, columns, rows, size, height, spacing, rowStep)
    for i = 1, min(count, #bar.buttons) do
        local button = bar.buttons[i].button
        local col, row = AB.Cell(i - 1, columns, rows, r, vertical, start)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", header, "TOPLEFT", col * step, -row * rowStep)
        button:SetSize(size, height)
    end
    if bar.index == BAR.STANCE then AB.LayoutStanceSlots(bar, count, size, columns, rows, r, step) end
    bar.count, bar.size, bar.height = count, size, height
    local mouse = not config[keys.ClickThrough]
    if bar.owned then
        local direction = FLYOUT_ATTRIBUTE[config[keys.FlyoutDirection]] or AutomaticFlyout(header, columns, rows)
        for i = 1, #bar.buttons do
            local record = bar.buttons[i]
            local button = record.button
            if button:GetAttribute("flyoutDirection") ~= direction then button:SetAttribute("flyoutDirection", direction) end
            if record.flyoutMarker then AB.FlyoutFrames.LayoutMarker(record, direction) end
            button:EnableMouse(mouse)
        end
        header:SetAttribute("count", count)
        header:SetAttribute("showempty", config[keys.ShowEmpty] and true or false)
        AB.Execute(header, AB.SNIPPET.GRID)
    else
        for i = 1, #bar.buttons do bar.buttons[i].button:EnableMouse(mouse) end
    end
    local background = bar.background
    NS.PaintGlowBorder(bar, header, background, bar.index <= 2 and config[keys.Background])
    if config[keys.Background] then
        local pad = AB.Snap(config[keys.BackgroundPadding])
        local px, py = config[keys.BackgroundPaddingX] or -1, config[keys.BackgroundPaddingY] or -1
        px, py = px < 0 and pad or AB.Snap(px), py < 0 and pad or AB.Snap(py)
        local x, y = AB.Snap(config[keys.BackgroundX] or 0), AB.Snap(config[keys.BackgroundY] or 0)
        local red, green, blue = S.RGB(config[keys.BackgroundColor])
        background:ClearAllPoints()
        background:SetPoint("TOPLEFT", header, "TOPLEFT", x - px, y + py)
        background:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", x + px, y - py)
        local shape = NS.ActionBarBackgroundShape(config[keys.BackgroundBorder], config[keys.BackgroundShape])
        local alpha = config[keys.BackgroundAlpha] / 100
        if shape ~= 1 or bar.roundedPanel then
            bar.roundedPanel = NS.Skin.PaintBarFill(background, shape, bar.roundedPanel, red, green, blue, alpha)
        else
            background:SetColorTexture(red, green, blue, alpha)
        end
        background:Show()
        -- AB.LayoutDecorations colors and places the edges after the style pass.
        if config[keys.BackgroundBorder] > 0 and not bar.backgroundEdges then
            bar.backgroundEdges = {}
            for i = 1, 4 do bar.backgroundEdges[i] = S.CreateTexture(header, nil, "BORDER") end
        end
    else
        background:Hide()
        if bar.backgroundEdges then for i = 1, 4 do bar.backgroundEdges[i]:Hide() end end
    end
end
