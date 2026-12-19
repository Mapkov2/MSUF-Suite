local _, P = ...
-- Moving loot row elements in the preview, as the damage meter does: drag,
-- arrow keys and the X/Y bar write one element's <id>OffsetX/Y, which moves
-- that element in every row. A drag only re-anchors the element's painted
-- regions while the pointer moves; the painter places everything from the
-- profile again after the single write on release.
-- Combat: EnableKeyboard and SetPropagateKeyboardInput are restricted
-- (SimpleFrameAPIDocumentation, wow-ui-source live). The controller is made
-- out of combat only, and PLAYER_REGEN_DISABLED, which fires before the
-- lockdown, drops the selection, the drag, the arrow bindings and the
-- keyboard; the editor shows no targets until combat ends.
local Move = {}
P.LootRollPreviewMove = Move
local S, M, Tr, Interaction = P.S, P.M, P.Tr, P.PreviewInteraction
local ID = "lootRolls"
local ELEMENTS = {}
for _, element in ipairs(P.Suite.LootRollElements) do ELEMENTS[element.id] = element end
Move.Elements = ELEMENTS
local REGIONS = { icon = "item", name = "name", details = "details", result = "status",
    remaining = "remaining", timer = "timer" }

local function Read(target)
    local config, element = S.Config(ID), target.element
    return config[element.xKey], config[element.yKey]
end

-- A drag may only commit into the profile, table and values it began under.
local function Current(editor)
    local claim, config = editor.claim, S.Config(ID)
    return claim ~= nil and claim.current() and claim.config == config
        and config[claim.element.xKey] == claim.x and config[claim.element.yKey] == claim.y
end

local function Write(editor, target, x, y, dragged)
    local element = target.element
    if not element or P.Combat() or not editor.ui.stage:IsVisible() or not target:IsShown() then return false end
    if editor.config ~= S.Config(ID) or (dragged and not Current(editor)) then return false end
    local rules = P.catalog[ID].rules
    local xRule, yRule = rules[element.xKey], rules[element.yKey]
    x = math.max(xRule.min, math.min(xRule.max, math.floor(x + .5)))
    y = math.max(yRule.min, math.min(yRule.max, math.floor(y + .5)))
    local oldX, oldY = Read(target)
    if x == oldX and y == oldY then return false end
    return P.SetMany(ID, { [element.xKey] = x, [element.yKey] = y }) ~= false
end

local function Reset(editor, target)
    local rules = target.element and P.catalog[ID].rules
    if not rules then return false end
    return Write(editor, target, rules[target.element.xKey].default, rules[target.element.yKey].default)
end

-- Every painted region of one element, in all rows.
local function Collect(view, element, out)
    for index = 1, view.viewCount or 0 do
        local row = view.rows[index]
        if row.frame:IsShown() and element.id == "buttons" then
            for _, action in ipairs(row.actions) do
                if action.button:IsShown() then out[#out + 1] = action.button end
            end
        elseif row.frame:IsShown() then
            out[#out + 1] = row[REGIONS[element.id]]
        end
    end
    return out
end

local function Claim(editor, target)
    local element, config = target.element, S.Config(ID)
    local claim = { target = target, element = element, current = P.ProfileGuard(), config = config,
        x = config[element.xKey], y = config[element.yKey], anchors = {} }
    for _, region in ipairs(Collect(editor.view, element, {})) do
        local points = { region = region }
        for index = 1, region:GetNumPoints() do points[index] = { region:GetPoint(index) } end
        claim.anchors[#claim.anchors + 1] = points
    end
    editor.claim = claim
end

local function Follow(editor, target, dx, dy)
    local claim = editor.claim
    if not claim or claim.target ~= target then return end
    if not Current(editor) then
        editor.kit:Cancel()
        return
    end
    if claim.drawX == dx and claim.drawY == dy then return end
    claim.drawX, claim.drawY = dx, dy
    for _, points in ipairs(claim.anchors) do
        local region = points.region
        region:ClearAllPoints()
        for _, point in ipairs(points) do region:SetPoint(point[1], point[2], point[3], point[4] + dx, point[5] + dy) end
    end
end

-- One canonical shown target per element id so multi-row targets do not duplicate inside a Shift group.
local function ElementMember(editor, target)
    local element = target and target.element
    if not element then return nil end
    for _, each in ipairs(editor.byElement[element.id] or {}) do
        if each:IsShown() then return each end
    end
    return target
end

local function ElementGrouped(editor, element)
    if not (element and editor.kit and editor.kit.group) then return false end
    for member in pairs(editor.kit.group) do
        if member.element == element then return true end
    end
    return false
end

-- Outlines: the hovered target, every row of the selected element, and every row of a Shift group member.
function Move.Light(editor)
    local selected = editor.kit and editor.kit:Selected()
    local group = selected and (selected.element or selected.layer)
    for _, target in ipairs(editor.targets) do
        local lit = target == editor.hovered or (group ~= nil and (target.element or target.layer) == group)
            or ElementGrouped(editor, target.element)
        Interaction.Outline(target, lit and target:IsShown())
    end
end

local function Tip(editor, target, entering)
    if entering then editor.hovered = target elseif editor.hovered == target then editor.hovered = nil end
    Move.Light(editor)
end

-- Typed X/Y text belongs to the element it was typed for: commit it before
-- the selection moves (the bar commits to whatever is selected on blur).
local function SettleInput(input)
    if not input then return end
    local focused = input:HasFocus()
    if not P.Suite.IsSecret(focused) and focused then input:ClearFocus() end
end

local function Settle(editor)
    local bar = editor.bar
    if not bar then return end
    local focus, known = P.Suite.PreviewKit.KeyboardFocus()
    if not known then
        SettleInput(bar.editX)
        SettleInput(bar.editY)
    elseif focus and (focus == bar.editX or focus == bar.editY) then
        focus:ClearFocus()
    end
end

local Keyboard

-- The stage takes keys (Tab, Escape; arrows also come by binding) only while
-- an element is selected, so other key presses never pass through here.
local function Selected(editor)
    local selected = editor.kit and editor.kit:Selected()
    if selected then P.LootRollPreviewProperties.Show(editor, selected.element and selected.element.id or "rows") end
    P.LootRollPreviewProperties.Attach(editor)
    Move.Light(editor)
    Keyboard(editor, editor.kit ~= nil and editor.kit:Selected() ~= nil and editor.ui.stage:IsVisible())
    if editor.bar then M.PreviewSelectionBar.Refresh(editor.ui.stage) end
end

local function Drag(editor, target, phase)
    if phase == "press" then
        Claim(editor, target)
    elseif phase == "done" or phase == "cancel" then
        editor.claim = nil
    end
end

local function Cycle(editor, backwards)
    if not editor.bar or editor.kit:Typing() then return false end
    return M.PreviewSelectionBar.CycleHandle(editor.ui.stage, backwards) == true
end

-- Arrows go to the host's handler; Tab and Escape stay with this preview.
local function KeyDown(editor, arrows, frame, key)
    if InCombatLockdown() then return false end
    if key ~= "TAB" and key ~= "ESCAPE" then return arrows(frame, key) end
    local consumed = false
    if key == "TAB" then
        consumed = Cycle(editor, IsShiftKeyDown())
    elseif editor.kit.group or editor.kit:Selected() then
        if editor.kit.group then editor.kit:Ungroup() else editor.kit:Release() end
        consumed = true
    end
    frame:SetPropagateKeyboardInput(not consumed)
    return consumed
end

Keyboard = function(editor, enabled)
    local stage = editor.ui.stage
    enabled = enabled == true
    if not editor.kit or InCombatLockdown() or editor.keyboard == enabled then return end
    editor.keyboard = enabled
    stage:EnableKeyboard(enabled)
    stage:SetPropagateKeyboardInput(true)
end

local function Controller(editor)
    local ui = editor.ui
    local host = P.Suite.PreviewKit.NewHost(nil, { frame = ui.stage, paint = function() ui.Paint() end })
    local bindings = { ownerName = "MSUF_SuiteLootPreview_NudgeOwner", activeName = "MSUF_SuiteLootPreview_ActiveNudgeBox",
        buttonPrefix = "MSUF_SuiteLootPreview_Nudge", onClick = function(_, dx, dy) return editor.kit:Arrow(dx, dy) end }
    local kit = Interaction.Handles(host, {
        owner = ui.stage, threshold = 2, rekey = true, manualDrag = true, bindings = bindings,
        pointerHeld = function() return IsMouseButtonDown("LeftButton") end,
        combat = function() return P.Combat() or not ui.stage:IsVisible() end,
        overlap = { groupKey = function(target) return target.element and target.element.id or "rows" end },
        group = P.PreviewGroup.Options(ID, {
            member = function(target) return ElementMember(editor, target) end,
            limits = function(target)
                local rules = P.catalog[ID].rules
                return rules[target.element.xKey], rules[target.element.yKey]
            end,
            target = function(target) return target.source or target end,
        }),
        tip = function(target, entering) Tip(editor, target, entering) end,
        select = function() Selected(editor) end,
        drag = function(target, phase) Drag(editor, target, phase) end,
        escape = function() editor.kit:Release() end,
        tab = function(backwards) return Cycle(editor, backwards) end,
    })
    local arrows = kit.opts.keydown
    if arrows then kit.opts.keydown = function(frame, key) return KeyDown(editor, arrows, frame, key) end end
    local baseSelect = kit.Select
    function kit:Select(target)
        if target ~= self:Selected() then Settle(editor) end
        return baseSelect(self, target)
    end
    editor.kit = kit
end

-- One kit entry per painted target. A click selects; the rows select the
-- whole window and never move.
local function Enroll(editor, target)
    local element = target.element
    editor.kit:Add(target, target, function() if element then return Read(target) end end,
        element and function(x, y, dragged) return Write(editor, target, x, y, dragged) end or nil, {
            follow = element and function(_, dx, dy) Follow(editor, target, dx, dy) end or nil,
        })
    target:HookScript("OnHide", function() Tip(editor, target, false) end)
    target.enrolled = true
end

function Move.Suspend(editor)
    if not editor.kit or InCombatLockdown() then return end
    Settle(editor)
    editor.kit:Release()
    editor.kit.opts.focus(editor.ui.stage, nil, false)
    editor.claim = nil
    Keyboard(editor, false)
    if editor.grips then editor.grips:Hide() end
end

-- Out of combat, after each paint: make the controller once, enroll new
-- targets, keep a stale drag from committing and list one target per element
-- for the X/Y bar's Tab cycle.
function Move.Bind(editor, view)
    editor.view = view
    if P.Combat() or InCombatLockdown() then return end
    if not editor.kit then
        Controller(editor)
        Keyboard(editor, false)
    end
    if editor.config ~= S.Config(ID) then
        Move.Suspend(editor)
        editor.config = S.Config(ID)
    end
    for _, target in ipairs(editor.targets) do
        if not target.enrolled then Enroll(editor, target) end
    end
    if editor.kit.drag and not Current(editor) then editor.kit:Cancel() end
    if editor.claim then editor.claim.drawX = nil end
    wipe(editor.movables)
    for _, element in ipairs(P.Suite.LootRollElements) do
        for _, target in ipairs(editor.byElement[element.id]) do
            if target:IsShown() then
                editor.movables[#editor.movables + 1] = target
                break
            end
        end
    end
    Selected(editor)
end

local function Bar(editor, parent, y, width)
    if not M.PreviewSelectionBar then return y end
    local stage = editor.ui.stage
    local bar = M.PreviewSelectionBar.Create(stage, {
        Tr = Tr, Theme = function() return P.T end,
        HandleList = function() return editor.movables end,
        HandleLabel = function(target) return target._label end,
        IsPlaced = function(target) return target.element ~= nil and target:IsVisible() end,
        ReadOffsets = function(_, target) return Read(target) end,
        WriteOffsets = function(_, target, x, offsetY) return Write(editor, target, x, offsetY) end,
        NudgeDelta = function(_, dx, dy) return editor.kit ~= nil and editor.kit:Nudge(dx, dy) end,
        ResetOffsets = function(_, target) return Reset(editor, target) end,
        SelectHandle = function(_, target)
            if not editor.kit or P.Combat() then return false end
            editor.kit:Select(target)
            return true
        end,
        UpdateHint = function() end,
    })
    bar:SetParent(parent)
    editor.bar = Interaction.DropOpenSettings(bar, nil, "Reset position")
    Interaction.LayoutSelectionBar(bar, width)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    return y - bar:GetHeight() - 8
end

function Move.Build(editor, parent, y, width)
    local stage = editor.ui.stage
    editor.movables, editor.config = {}, S.Config(ID)
    editor.groupHint = P.PreviewGroup.Hint(stage)
    y = Bar(editor, parent, y, width)
    stage:HookScript("OnShow", function() stage:RegisterEvent("PLAYER_REGEN_DISABLED") end)
    stage:HookScript("OnHide", function() Move.Suspend(editor) end)
    stage:HookScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then Move.Suspend(editor) end
    end)
    if stage:IsVisible() then stage:RegisterEvent("PLAYER_REGEN_DISABLED") end
    return y
end
