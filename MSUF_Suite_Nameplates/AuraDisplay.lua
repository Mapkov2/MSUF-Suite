local _, private = ...
local NS, S = private.NS, private.Suite
local Model, Filter, Kinds = NS.NameplateAuraDisplay, private.AuraFilter, NS.NameplateKinds
local PlateScope = private.PlateScope
-- The Suite creates containers only for explicitly tracked Custom and DoT
-- rows. Blizzard owns their aura evaluation and the standard nameplate rows.
local Display = {}
private.AuraDisplay = Display
local states = setmetatable({}, { __mode = "k" })
local pending = setmetatable({}, { __mode = "k" })
local owner, repaint, listen, plan, revision, waitFrame, stackOptions, targetUF
local artListening, waitListening = false, false
local barDirElapsed, barDirRemaining
local active, editMode = false, false
local EMPTY = { includeSpellIDs = {} }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local SQUARE = "RECTANGLE"
local SORT = { "Default", "ExpirationOnly", "NameOnly", "AuraInstanceIDOnly", "ImportantOnly" }
local function SameIDs(left, right)
    if left == right then return true end
    if not left or not right then return false end
    for id in pairs(left) do if not right[id] then return false end end
    for id in pairs(right) do if not left[id] then return false end end
    return true
end
local OUTLINE = { "", "OUTLINE", "THICKOUTLINE" }
local TEXT_SWITCH = { Time = "timeText", Stack = "stackText" }
-- AddAuraGroup builds ten buttons (FrameCreationBatchSize) before it returns,
-- whatever the group's frame limit is and whether the unit has an aura or not
-- (Blizzard_CustomAuraContainer.lua). That is 7.4 ms of protected set-up
-- (2026-11-11 combat trace), so all plates together make one group a frame.
-- The groups a record still misses are kept in record.missing, and the records
-- of plates that appear together wait in line for the next frames.
local ramping, waiting = {}, {}
local rampJob, builtAt
local RampStep, Group
local rampBlocked

local function QueueRamp()
    if rampBlocked then return end
    if not rampJob then rampJob = owner.context:Coalesce(0, RampStep) end
    rampJob:Request()
end

local function Ramp(record)
    if ramping[record] then return end
    ramping[record] = true
    waiting[#waiting + 1] = record
    QueueRamp()
end

local function ResumeRamp()
    rampBlocked = nil
    if active and waiting[1] then QueueRamp() end
end

-- The first record in line that still misses a group. One whose plate was
-- hidden leaves the line; Show queues it again.
local function NextInLine()
    local record = waiting[1]
    while record and not (record.shown and record.missing[1]) do
        ramping[record] = nil
        table.remove(waiting, 1)
        record = waiting[1]
    end
    return record
end

RampStep = function()
    if NS.Client.AuraBuildBlocked() then
        rampBlocked = true
        NS.Client.AfterAuraBuild(ramping, ResumeRamp)
        return
    end
    local record = NextInLine()
    if record and GetTime() ~= builtAt then
        Group(record, record.c, unpack(table.remove(record.missing, 1), 1, 7))
        record = NextInLine()
    end
    if record then QueueRamp() end
end

local Accessible = private.CanAccessContext

local function OnWaitEvent(_, event)
    if event == "PLAYER_REGEN_ENABLED" and NS.InCombat() and not NS.IsCombatLocked() and NS.CombatGate then
        NS.CombatGate.RunOrDefer("nameplates:aura-display", Display.Resume)
        return
    end
    Display.Resume()
end
local function Wait(uf)
    pending[uf] = true
    if waitListening then return end
    if not waitFrame then
        waitFrame = CreateFrame("Frame")
        waitFrame:SetScript("OnEvent", OnWaitEvent)
    end
    waitFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    waitFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    waitFrame:RegisterEvent("AURA_DATA_PROVIDER_SWITCH")
    waitListening = true
end

local function Unwait()
    if waitListening and not next(pending) then waitFrame:UnregisterAllEvents() waitListening = false end
end

function Display.Restore(uf)
    if targetUF == uf then targetUF = nil end
    local state = states[uf]
    if state and state.visible then
        if state.duplicateTracked then
            private.Auras.SetDuplicateState(uf, nil)
            state.duplicateTracked = nil
        end
        if Accessible(state.wrapper) then state.wrapper:Hide() end
        for _, side in pairs(state.sides) do
            for _, record in pairs(side.records) do
                if Accessible(record.frame) then record.frame:SetEnabled(false) end
                for index = 1, record.slotCount do record.slots[index].anchor:Hide() end
                record.unit, record.shown = nil, false
            end
        end
        state.visible = false
    end
    pending[uf] = nil
    Unwait()
end

local function Edges(parent)
    return { parent:CreateTexture(nil, "OVERLAY"), parent:CreateTexture(nil, "OVERLAY"),
        parent:CreateTexture(nil, "OVERLAY"), parent:CreateTexture(nil, "OVERLAY") }
end

local function Border(edges, parent, width)
    for i = 1, 4 do edges[i]:ClearAllPoints() end
    edges[1]:SetPoint("TOPLEFT", parent, "TOPLEFT")
    edges[1]:SetPoint("TOPRIGHT", parent, "TOPRIGHT")
    edges[1]:SetHeight(width)
    edges[2]:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT")
    edges[2]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")
    edges[2]:SetHeight(width)
    edges[3]:SetPoint("TOPLEFT", parent, "TOPLEFT")
    edges[3]:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT")
    edges[3]:SetWidth(width)
    edges[4]:SetPoint("TOPRIGHT", parent, "TOPRIGHT")
    edges[4]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")
    edges[4]:SetWidth(width)
end

local function Child(parent, level)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    frame:SetFrameLevel(level)
    return frame
end

local function Font(part, c, field)
    local values, text, label = c.look, c.text[field], part[field]
    S.SetStyledFont(label, values.font, text.size, NS.PrefixedTextArgs(values, "auraText", OUTLINE[values.auraTextOutline or 2]))
    label:ClearAllPoints()
    label:SetPoint(text.point, part.button, text.point, text.x, text.y)
    label:SetTextColor(NS.RGB(values["aura" .. field .. "Color"]))
end

local function Any(part) return part.slot and part.slot.any == true or part.anyGroup end

-- Blizzard keeps a button's dispel textures and their copied options until
-- ClearDispelTypeTextures (CustomAuraButton.lua: set in OnLoad_Intrinsic and
-- there only), through SetUnit and every aura update. part.dispelBound is the
-- options table the button holds, false for none, nil while unknown.
local function Ring(texture, button, width)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", button, "TOPLEFT", -width, width)
    texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", width, -width)
end

local function BindDispel(record, part)
    local want = record.c.dispel and record.c.look.dispel or false
    part.dispelBound = nil
    if want then
        if not part.dispel then
            part.dispel = part.button:CreateTexture(nil, "BACKGROUND")
            Ring(part.dispel, part.button, record.c.look.auraHighlightSize)
        end
        part.button:AddDispelTypeTexture(part.dispel, want)
    end
    part.dispelBound = want
end

-- A restyle that leaves the binding as it is costs no protected call
-- (2026-11 Forever traces: 0.148-0.871 ms a rebind).
local function RebindDispel(record, part)
    local bound = part.dispelBound
    if bound == (record.c.dispel and record.c.look.dispel or false) then return end
    part.dispelBound = nil
    if bound ~= false then part.button:ClearDispelTypeTextures() end
    BindDispel(record, part)
end

local function DurationBar(part, c)
    local button, bar = part.button, part.durationBar
    if not c.durationBar then
        if part.durationBarBound then
            button:ClearDurationBar()
            part.durationBarBound = false
            part.durationBarDir = nil
        end
        if bar then bar:Hide() end
        return
    end
    if not bar then
        bar = CreateFrame("StatusBar", nil, button)
        bar:SetStatusBarTexture(WHITE)
        bar:SetFrameLevel(button:GetFrameLevel() + 2)
        bar:SetMinMaxValues(0, 1)
        part.durationBar = bar
    end
    local edge, y = c.durationBarTop and "TOP" or "BOTTOM", c.durationBarTop and -1 or 1
    bar:ClearAllPoints()
    bar:SetPoint(edge .. "LEFT", button, edge .. "LEFT", 1, y)
    bar:SetPoint(edge .. "RIGHT", button, edge .. "RIGHT", -1, y)
    bar:SetHeight(c.durationBarHeight)
    bar:SetStatusBarColor(NS.RGB(c.durationBarColor))
    bar:Show()
    local elapsed = c.durationBarElapsed == true
    if not part.durationBarBound or part.durationBarDir ~= elapsed then
        if not barDirElapsed then
            local dir = Enum.StatusBarTimerDirection
            barDirElapsed, barDirRemaining = { direction = dir.ElapsedTime }, { direction = dir.RemainingTime }
        end
        button:SetDurationBar(bar, elapsed and barDirElapsed or barDirRemaining)
        part.durationBarBound = true
        part.durationBarDir = elapsed
    end
end

-- The native binding formats protected durations. One immutable formatter
-- per slider value; the default path never builds a formatter.
local durationTextOptions = {}
local function DurationText(part, decimals)
    if part.timeBound and part.timeDecimals == decimals then return end
    local options = durationTextOptions[decimals]
    if not options and decimals > 0 then
        local up, down = Enum.NumericRuleFormatRounding.Up, Enum.NumericRuleFormatRounding.Down
        local formatter = C_StringUtil.CreateNumericRuleFormatter()
        formatter:SetBreakpoints({
            { threshold = 0, step = .1, rounding = up, min = .1, format = "%.1f" },
            { threshold = decimals, step = 1, rounding = up, format = "%.0f" },
            { threshold = 60, format = "%d:%02d", rounding = down,
                components = { { div = 60, rounding = down }, { mod = 60, rounding = down } } },
            { threshold = 3600, format = "%d:%02d", rounding = down,
                components = { { div = 3600, rounding = down }, { div = 60, mod = 60, rounding = down } } },
        })
        options = { textFormatter = formatter }
        durationTextOptions[decimals] = options
    end
    part.button:SetDurationText(part.Time, options)
    part.timeBound = true
    part.timeDecimals = decimals
end

local function StylePandemic(part, button, values, c, emphasis)
    if (emphasis and emphasis.spellPandemic or values.auraPandemicHighlight and c.pandemic) == true then
        if not part.pandemic then
            local level = button:GetFrameLevel()
            part.pandemic = Child(button, level + 3)
            part.pandemicStyle = Child(part.pandemic, level + 3)
            part.pandemicEdges = Edges(part.pandemicStyle)
            if part.bound then button:AddPandemicRegion(part.pandemic) end
        end
        Border(part.pandemicEdges, part.pandemicStyle, values.auraHighlightSize)
        local r, g, b = NS.RGB(values.auraPandemicColor)
        for _, texture in ipairs(part.pandemicEdges) do texture:SetColorTexture(r, g, b) end
        part.pandemicStyle:Show()
    elseif part.pandemicStyle then
        part.pandemicStyle:Hide()
    end
end

local function StyleMedia(part, button, c, values, width, height, wantIcon, wantCooldown)
    local shapeDirty = false
    if wantIcon then
        if not part.icon then
            part.icon = button:CreateTexture(nil, "ARTWORK")
            part.icon:SetAllPoints(button)
            shapeDirty = true
        end
        part.icon:SetTexCoord(c.crop, 1 - c.crop, c.crop, 1 - c.crop)
        part.icon:SetAlpha(1)
        part.icon:Show()
    elseif part.icon then part.icon:Hide() end
    if wantCooldown then
        if not part.cooldown then
            local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            cd:SetAllPoints(button)
            cd:SetDrawBling(false)
            cd:SetHideCountdownNumbers(true)
            cd:SetFrameLevel(button:GetFrameLevel() + 1)
            part.cooldown, part.cooldowns, shapeDirty = cd, nil, true
        end
        part.cooldown:SetReverse(c.swipeReverse)
        part.cooldown:SetAlpha(values.auraSwipeAlpha / 100)
        part.cooldown:Show()
    elseif part.cooldown then part.cooldown:Hide() end
    if wantIcon or wantCooldown then
        if (part.shape or SQUARE) ~= plan.iconShape or (shapeDirty and plan.iconShape ~= SQUARE) then
            part.shape = plan.iconShape
            if part.cooldown then
                part.cooldowns = part.cooldowns or { part.cooldown }
                part.cooldowns[1] = part.cooldown
            end
            NS.HostBridge.ApplyIconShape(button, part.shape, part.icon or button,
                part.cooldown and part.cooldowns or nil, part.icon)
        end
    elseif part.shape and part.shape ~= SQUARE then
        part.shape = SQUARE
        NS.HostBridge.ApplyIconShape(button, SQUARE, button, part.cooldown and part.cooldowns or nil, part.icon)
    end
    local look = c.iconSkin and plan.iconLook
    if look or part.skinned then
        part.skinned = NS.HostBridge.PaintIconSkin(button, look or nil, width, height, part.icon or button, true)
    end
end

local function StyleTextField(part, button, c, field, want, offset)
    local hostKey = field .. "Host"
    if want then
        if not part[field] then
            part[hostKey] = Child(button, button:GetFrameLevel() + offset)
            part[field] = part[hostKey]:CreateFontString(nil, "OVERLAY")
        end
        Font(part, c, field)
        part[hostKey]:Show()
    elseif part[hostKey] then part[hostKey]:Hide() end
end

local function BindPart(record, part, c, button, wantIcon, wantCooldown, wantTime, wantStack)
    -- Bind last. Blizzard seals bound regions and seals the button after initializeFrame returns.
    if wantIcon then
        if not part.iconBound then button:SetIcon(part.icon) part.iconBound = true end
    elseif part.iconBound then button:ClearIcon() part.iconBound = false end
    if wantCooldown then
        if not part.cooldownBound then button:SetDurationCooldown(part.cooldown) part.cooldownBound = true end
    elseif part.cooldownBound then button:ClearDurationCooldown() part.cooldownBound = false end
    if wantTime then
        DurationText(part, c.timeDecimals)
    elseif part.timeBound then button:ClearDurationText() part.timeBound, part.timeDecimals = false, nil end
    if wantStack then
        local wantOpts = Any(part) and stackOptions or false
        if not part.stackBound or part.stackOptions ~= wantOpts then
            button:SetApplicationCount(part.Stack, wantOpts or nil)
            part.stackBound, part.stackOptions = true, wantOpts
        end
    elseif part.stackBound then button:ClearApplicationCount() part.stackBound, part.stackOptions = false, nil end
    if part.bound then
        RebindDispel(record, part)
    else
        BindDispel(record, part)
        if part.pandemic then button:AddPandemicRegion(part.pandemic) end
        part.bound = true
    end
end

local function StylePart(record, part)
    local c, button = record.c, part.button
    local values = c.look
    local emphasis = part.slot and part.slot.appearance or record.groupAppearance and record.groupAppearance[part.group]
    local width, height = emphasis and emphasis.width or c.width, emphasis and emphasis.height or c.height
    local mouse = c.tooltip and not c.clickthrough
    local wantIcon = not c.barOnly
    local wantCooldown = wantIcon and values.auraSwipe and c.swipe and values.auraSwipeAlpha > 0
    local wantTime, wantStack = values.auraTimeText and c[TEXT_SWITCH.Time], values.auraStackText and c[TEXT_SWITCH.Stack]
    button:SetSize(width, height)
    button:SetAlpha(c.alpha)
    button:SetMouseClickEnabled(mouse)
    button:SetMouseMotionEnabled(mouse)
    StyleMedia(part, button, c, values, width, height, wantIcon, wantCooldown)
    StyleTextField(part, button, c, "Time", wantTime, 4)
    StyleTextField(part, button, c, "Stack", wantStack, 5)
    DurationBar(part, c)
    if part.dispel then Ring(part.dispel, button, values.auraHighlightSize) end
    StylePandemic(part, button, values, c, emphasis)
    if emphasis and emphasis.spellGlow then
        if not part.spellGlow then
            part.spellGlow = button:CreateTexture(nil, "OVERLAY")
            part.spellGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            part.spellGlow:SetBlendMode("ADD")
        end
        Ring(part.spellGlow, button, 2)
        part.spellGlow:Show()
    elseif part.glowShown and part.spellGlow then part.spellGlow:Hide() end
    part.glowShown = emphasis and emphasis.spellGlow
    BindPart(record, part, c, button, wantIcon, wantCooldown, wantTime, wantStack)
end

local function Initialize(record, button, slot, anyGroup, group)
    local part = { button = button, slot = slot, anyGroup = anyGroup == true, group = group }
    if slot then button:SetAllPoints(slot.anchor) end
    button:SetTooltipAnchorPoint("ANCHOR_BOTTOMRIGHT")
    StylePart(record, part)
    record.parts[#record.parts + 1] = part
end

local function NewRecord(state, c)
    local frame = CreateFrame("AuraContainer", nil, state.wrapper, "CustomAuraContainerTemplate")
    frame:SetEnabled(false)
    NS.Client.RealAurasOnly(frame)
    return { frame = frame, parts = {}, slots = {}, slotCount = 0, groups = {}, key = c.key }
end

local function Place(state, record, c)
    local frame, direction = record.frame, AnchorUtil.FlowDirection
    record.level = state.wrapper:GetFrameLevel() + c.layer
    frame:ClearAllPoints()
    frame:SetPoint(c.point, state.health, c.relative, c.x, c.y)
    frame:SetSize(c.emphasisGridWidth or c.gridWidth, c.emphasisGridHeight or c.gridHeight)
    frame:SetFrameLevel(record.level)
    frame:SetFlowLayoutAnchorPoint(c.flowPoint)
    frame:SetFlowLayoutGrowthDirection(direction[c.horizontal], direction[c.vertical])
    frame:SetFlowLayoutMaximumLineSize(c.lineSize)
    frame:SetFlowLayoutPadding(c.padding, c.padding, c.padding, c.padding)
end
local function ClearGroups(record)
    for name in pairs(record.groups) do record.frame:SetAuraGroupCandidateFilters(name, EMPTY) end
end
local function NewSlot(state, record, index)
    local slot = { index = index, key = "slot" .. index, anchor = CreateFrame("Frame", nil, state.wrapper) }
    record.slots[index] = slot
    return slot
end
-- Hold the first changed candidate until we know whether a visible row needs a batch.
local function Slots(state, record, c, batch)
    local pending
    if record.slotCount == 0 then ClearGroups(record) end
    for index, row in ipairs(c.rows) do
        local slot, fixed = record.slots[index] or NewSlot(state, record, index), c.fixedSlots[index]
        local anchor, appearance, id = slot.anchor, fixed.appearance or c, fixed.artID
        slot.appearance, slot.any = fixed.appearance, row.any
        anchor:SetSize(appearance.width, appearance.height)
        anchor:ClearAllPoints()
        anchor:SetPoint(c.flowPoint, record.frame, c.flowPoint, fixed.x, fixed.y)
        anchor:SetFrameLevel(record.level)
        if id then
            if not slot.texture then
                slot.texture = anchor:CreateTexture(nil, "BACKGROUND")
                slot.texture:SetAllPoints(anchor)
                slot.texture:SetDesaturated(true)
            end
            local texture = Filter.SpellArt(plan, id)
            if texture or slot.artID ~= id then Filter.MissingArt(slot, texture) end
            slot.texture:SetTexCoord(c.crop, c.cropMax, c.crop, c.cropMax)
            slot.texture:SetAlpha(c.missingOpacity)
            slot.texture:Show()
        elseif slot.texture then
            slot.texture:Hide()
        end
        slot.artID = id
        anchor:SetShown(record.shown == true)
        local old, candidate = slot.candidate, fixed.candidate
        if not old then
            record.frame:AddAuraSlot(slot.key, row.filter, { candidateFilters = candidate, sortMethod = AuraContainerSortMethod.ExpirationOnly,
                initializeFrame = function(button) Initialize(record, button, slot) end })
        else
            if old.maxDuration ~= candidate.maxDuration or not SameIDs(old.includeSpellIDs, candidate.includeSpellIDs)
                or not SameIDs(old.excludeSpellIDs, candidate.excludeSpellIDs) then
                if record.shown and not batch and (pending or c.count ~= record.slotCount) then
                    record.frame:SetEnabled(false)
                    batch = true
                end
                if record.shown and not batch then
                    pending = slot
                else
                    record.frame:SetAuraSlotCandidateFilters(slot.key, candidate)
                end
            end
            if slot.filter ~= row.filter then record.frame:SetAuraSlotFilterString(slot.key, row.filter) end
            if index > record.slotCount then record.frame:SetAuraSlotEnabled(slot.key, true) end
        end
        slot.candidate, slot.filter = candidate, row.filter
    end
    if pending then record.frame:SetAuraSlotCandidateFilters(pending.key, pending.candidate) end
    return batch
end

-- Flow packs active auras. Auras from every player need a separate group and filter.
-- GetTime does not change within a frame: a second new group waits for the next one.
Group = function(record, c, name, index, filter, candidate, count, anyGroup, emphasis)
    local frame = record.frame
    if not record.groups[name] then
        if count == 0 then return end
        local now = GetTime()
        if now == builtAt then
            record.missing[#record.missing + 1] = { name, index, filter, candidate, count, anyGroup, emphasis }
            return
        end
        builtAt = now
        frame:AddAuraGroup(name, filter, { maxFrameCount = count, candidateFilters = candidate,
            initializeFrame = function(button) Initialize(record, button, nil, anyGroup, name) end })
        record.groups[name] = true
    else
        frame:SetAuraGroupFilterString(name, filter)
        frame:SetAuraGroupCandidateFilters(name, count > 0 and candidate or EMPTY)
        if count > 0 then frame:SetAuraGroupMaxFrameCount(name, count) end
    end
    local size = emphasis or c
    local layout = { elementWidth = size.width, elementHeight = size.height, elementSpacing = c.gap, lineSpacing = c.gap }
    if c.anyCount > 0 or record.groups.any or record.groupOrder then
        layout.groupSpacing, layout.groupLineSpacing, layout.layoutIndex = c.gap, c.gap, index
    end
    frame:SetAuraGroupLayout(name, layout)
    frame:SetAuraGroupSortMethod(name, AuraContainerSortMethod[SORT[c.sort]],
        c.reverse and AuraContainerSortDirection.Reverse or AuraContainerSortDirection.Normal)
end

-- Blizzard seals new buttons after Initialize, so only restyle existing ones.
local function Configure(state, record, c, excluded)
    local styled, count = #record.parts, c.fixed and c.count or 0
    record.c, record.missing = c, {}
    if c.hideDuplicates and not record.dedup then record.dedup = {} end
    if c.enabled then
        Place(state, record, c)
        local batch = record.shown and (math.abs(record.slotCount - count) > 1 or (count == 0) ~= (record.slotCount == 0))
        if batch then record.frame:SetEnabled(false) end
        if c.fixed then batch = Slots(state, record, c, batch) end
        for index = count + 1, record.slotCount do
            local slot = record.slots[index]
            slot.anchor:Hide()
            record.frame:SetAuraSlotEnabled(slot.key, false)
        end
        record.slotCount = count
        if not c.fixed then Filter.ConfigureGroups(record, c, Group, ClearGroups, EMPTY) end
        if batch then record.frame:SetEnabled(true) end
        for index = 1, styled do
            local part = record.parts[index]
            if not part.slot or part.slot.index <= count then StylePart(record, part) end
        end
    end
    record.sig, record.style, record.iconLook, record.iconShape = c.sig, c.look.style, plan.iconLook, plan.iconShape
    record.excluded, record.fontRevision = excluded, plan.fontRevision
end

-- Sealed aura regions refuse edits in combat and while auras are secret.
local function Mutable(side)
    if NS.InCombat() then return false end
    local secret = C_Secrets.ShouldAurasBeSecret()
    if not NS.Public(secret) or secret then return false end
    for _, record in pairs(side.records) do
        for _, part in ipairs(record.parts) do
            if not Accessible(part.button) then return false end
        end
    end
    return true
end

-- Build new containers immediately. Only edit existing ones while their regions are accessible.
local function ConfigureSide(state, kind, target)
    local side, mutable = state.sides[kind], nil
    local exclusions = plan.exclusions[kind]
    for _, c in ipairs(plan.scopes[kind]) do
        local record = side.records[c.key]
        if not record and c.enabled and (c.kind ~= "dots" or target) then
            record = NewRecord(state, c)
            side.records[c.key] = record
        end
        local skinChanged = record and (c.iconSkin and record.iconLook ~= plan.iconLook or record.iconShape ~= plan.iconShape)
        local excluded = exclusions and exclusions[c.key]
        if record and (record.sig ~= c.sig or record.style ~= c.look.style or skinChanged
            or record.fontRevision ~= plan.fontRevision or not SameIDs(record.excluded, excluded)) then
            if record.sig or record.parts[1] then
                if mutable == nil then mutable = Mutable(side) end
                if not mutable then return false end
            end
            Configure(state, record, c, excluded)
        end
    end
    side.revision = revision
    return true
end

local function New(uf, health)
    -- A child of the plate's unit frame inherits its scale, fade and lifetime.
    -- Ignore its children for bounds so sealed aura slots cannot enlarge it.
    local wrapper = CreateFrame("Frame", nil, uf, "DisableUntrustedLayoutScriptsTemplate")
    wrapper:SetIgnoringChildrenForBounds(true)
    wrapper:SetAllPoints(uf)
    wrapper:SetFrameLevel(uf:GetFrameLevel())
    wrapper:Hide()
    local state = { uf = uf, wrapper = wrapper, health = health, visible = false, sides = {} }
    for _, kind in ipairs(Kinds.List) do state.sides[kind] = { records = {} } end
    -- Blizzard hides its aura frame where a plate shows no auras (names
    -- only). Follow it; nothing is written to Blizzard's frame.
    local native = uf.AurasFrame
    if Accessible(native) then
        state.native = native
        NS.Safety.HookScript(native, "OnHide", function() wrapper:Hide() end)
        NS.Safety.HookScript(native, "OnShow", function() if state.visible then wrapper:Show() end end)
    end
    return state
end

local function Show(state, unit, kind, target)
    for key, side in pairs(state.sides) do
        for _, record in pairs(side.records) do
            local c = record.c
            local shown = key == kind and c.enabled and (c.kind ~= "dots" or target)
            if shown and (record.unit ~= unit or not record.shown) then record.frame:SetUnit(unit) end
            if record.shown ~= shown then
                record.frame:SetEnabled(shown)
                for index = 1, record.slotCount do
                    local slot = record.slots[index]
                    -- Filter.RepaintArt passes by a hidden row: it takes the current art when it returns.
                    local texture = shown and slot.artID and plan.spellArt[slot.artID]
                    if texture and slot.art ~= texture and slot.texture and Accessible(slot.texture) then Filter.MissingArt(slot, texture) end
                    slot.anchor:SetShown(shown)
                end
            end
            record.unit, record.shown = shown and unit or nil, shown
            if shown and record.missing[1] then Ramp(record) end
        end
    end
    local shown = true
    if state.native then
        shown = Accessible(state.native) and state.native:IsShown()
        shown = NS.Public(shown) and shown == true
    end
    state.wrapper:SetShown(shown)
    state.visible, state.unit, state.side, state.target = true, unit, kind, target
end

local function Used(unit, kind)
    -- Side-effect-free tests, cheapest first: a plate add with the display off
    -- reads two upvalues (suite_nameplates_contract plate-add budget).
    if not active or editMode or not NS.Public(unit) or type(unit) ~= "string" then return false end
    return plan.used[kind] == true
end

-- True while the plate shows the Suite's containers. A plate whose type has
-- no enabled container never gets a frame of ours.
function Display.Apply(uf, unit, enemy, scope)
    local kind = scope or PlateScope(uf) or enemy and "enemy" or "friendly"
    if not Used(unit, kind) then
        Display.Restore(uf)
        return false
    end
    local target = false
    if plan.targetOnly[kind] then
        local selected = UnitIsUnit(unit, "target")
        target = NS.Public(selected) and selected == true
        if target then targetUF = uf end
    end
    if not target and not plan.always[kind] then
        Display.Restore(uf)
        return false
    end
    local state = states[uf]
    if state and state.visible and state.unit == unit and state.side == kind and state.target == target
        and state.sides[kind].revision == revision and not pending[uf] then
        return true
    end
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not Accessible(health) then
        Wait(uf)
        return false
    end
    if not state then
        local native = uf.AurasFrame
        if native and not Accessible(native) then
            Wait(uf)
            return false
        end
        state = New(uf, health)
        states[uf] = state
    end
    local side, current = state.sides[kind], true
    if side.revision ~= revision or (target and not side.records.dots and plan.targetOnly[kind]) then
        if NS.Client.AuraBuildBlocked() then
            NS.Client.AfterAuraBuild(Display, Display.Resume)
            current = false
        else
            current = ConfigureSide(state, kind, target)
        end
    end
    if not current and not side.revision then
        -- Nothing of this side is complete yet: show it once it is.
        Display.Restore(uf)
        Wait(uf)
        return false
    end
    Show(state, unit, kind, target)
    if current then
        pending[uf] = nil
        Unwait()
    else
        Wait(uf)
    end
    local exclusions = current and plan.exclusions[kind]
    if (exclusions or state.duplicateTracked) then
        state.duplicateTracked = exclusions and (exclusions.buff or exclusions.debuff)
        private.Auras.SetDuplicateState(uf, state.duplicateTracked and state, exclusions)
    end
    return true
end

-- Target changes repaint just the previously selected and the new plate.
local function RefreshTarget(uf)
    if private.IsSkinSuppressed and private.IsSkinSuppressed(uf) then return end
    if not Accessible(uf) then return end
    local names = private.FriendlyNames
    if names and names.nameOnlyEnabled and names.IsNameOnly(uf) then return end
    local unit, friendly = uf.unit, uf.isFriend
    if NS.Public(unit) and NS.Public(friendly) then Display.Apply(uf, unit, friendly == false) end
end

function Display.TargetChanged(current)
    if not active or not next(plan.targetOnly) then return end
    local previous = targetUF
    targetUF = nil
    if previous ~= current then RefreshTarget(previous) end
    RefreshTarget(current)
end

function Display.SpellDataLoaded(_, _, id, success)
    if not active or not plan or not NS.Public(success) or success ~= true
        or not NS.Public(id) or type(id) ~= "number" then return end
    if not plan.artIDs[id] or (plan.spellArt[id] and not plan.staleArt[id]) then return end
    if Filter.SpellArt(plan, id, true) then Filter.RepaintArt(plan, states, id) end
end

local function SyncArtEvent()
    if not listen then return end
    local wanted = active and next(plan.artIDs) ~= nil
    if artListening == wanted then return end
    artListening = wanted
    if wanted then
        listen(owner, "SPELL_DATA_LOAD_RESULT", Display.SpellDataLoaded)
    else
        owner.context:RemoveEvent("SPELL_DATA_LOAD_RESULT")
    end
end

function Display.Configure(config, spellDataChanged)
    local wasActive = active
    active = config and Model.Active(config) or false
    Display.inUse = active
    if not active then
        Display.Release()
        return wasActive == true
    end
    if spellDataChanged and plan and not Model.SpellInputsChanged(config, plan) then
        if next(plan.artIDs) and Filter.SeedArt(plan) then Filter.RepaintArt(plan, states) end
        return false
    end
    local nextPlan = Model.Plan(config, nil, true)
    local bridge = NS.HostBridge
    nextPlan.iconShape, nextPlan.fontRevision = NS.ShapeArt.Follow("nameplates") or SQUARE, S.FontRevision
    if bridge and nextPlan.iconSkin then
        nextPlan.iconLook = bridge.IconSkinLook(nil, nextPlan.iconShape, nil, true)
        bridge.WatchIconSkins("nameplates", true)
    elseif bridge and plan and plan.iconSkin then
        bridge.WatchIconSkins("nameplates", false)
    end
    if plan and nextPlan.signature == plan.signature and nextPlan.iconLook == plan.iconLook
        and nextPlan.iconShape == plan.iconShape and nextPlan.fontRevision == plan.fontRevision then
        -- Identical rows can belong to a different spec or depend on different talents.
        plan.liveSpec, plan.liveDots = nextPlan.liveSpec, nextPlan.liveDots
        if spellDataChanged and next(plan.artIDs) and Filter.SeedArt(plan) then Filter.RepaintArt(plan, states) end
        return false
    end
    Filter.PrepareDisplay(nextPlan)
    Filter.SeedArt(nextPlan, plan and plan.spellArt)
    for kind, look in pairs(nextPlan.looks) do
        look.font = S.ResolveFont(look.auraFont) or S.GlobalFontPath()
        look.dispel = Filter.DispelOptions(look, plan and plan.looks[kind].dispel)
    end
    if not stackOptions then
        local formatter = C_StringUtil.CreateNumericRuleFormatter()
        formatter:SetBreakpoints({ { threshold = 0, format = "" }, { threshold = 1, format = "%d" } })
        stackOptions = { formatter = formatter }
    end
    plan, revision = nextPlan, (revision or 0) + 1
    SyncArtEvent()
    return true
end

function Display.Resume()
    if not next(pending) then return end
    if active and repaint then repaint(owner, pending) end
    Unwait()
end
function Display.SetEditMode(enabled) editMode = enabled == true end
function Display.Bind(module, refresh, listenEvent) owner, repaint, listen = module, refresh, listenEvent end
function Display.Release()
    if NS.CombatGate then NS.CombatGate.Cancel("nameplates:aura-display") end
    active, Display.inUse, targetUF = false, false, nil
    SyncArtEvent()
    if NS.HostBridge and plan and plan.iconSkin then NS.HostBridge.WatchIconSkins("nameplates", false) end
    plan = nil
    if rampJob then rampJob:Cancel() end
    if rampBlocked then
        NS.Client.CancelAuraBuild(ramping)
        rampBlocked = nil
    end
    for index = #waiting, 1, -1 do ramping[waiting[index]], waiting[index] = nil, nil end
    for uf in pairs(states) do Display.Restore(uf) end
    for uf in pairs(pending) do if not states[uf] then pending[uf] = nil end end
    Unwait()
end
