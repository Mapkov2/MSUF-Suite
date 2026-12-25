local _, Suite = ...
-- The installer owns these frames. Only public sample painters may render a
-- fitted draft here. Never use the meter's show-on-screen mode or live chat.
local Panels = {}
Suite.InstallerSamples.Panels = Panels
local S = Suite.Suite
local min, max = math.min, math.max

local function Passive(...)
    for i = 1, select("#", ...) do
        local frame = select(i, ...)
        if frame:IsMouseEnabled() then frame:EnableMouse(false) end
        if frame:IsMouseWheelEnabled() then frame:EnableMouseWheel(false) end
        Passive(frame:GetChildren())
    end
end

local function Meter(stage, c, index, step)
    local frame = stage.frame
    local kind = step == 1 and c.windowCount == 1 and "raid" or nil
    local win = S.DamageMeterDrawMenuPreview(frame, index, false, kind, c)
    stage.win = win
    local scale = c["w" .. index .. "Scale"] / 100
    win.frame:SetScale(scale)
    if step then
        local _, _, _, x, y = win.frame:GetPoint()
        win.frame:ClearAllPoints()
        win.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        frame:SetSize(win.previewWidth * scale, win.previewHeight * scale)
    else
        win.frame:ClearAllPoints()
        win.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
        -- A free combat timer belongs to the screen once, not above every window.
        if win.previewTimerShown and c.timerAnchor == 1 then
            local timer = win.sampleTimer
            timer:SetShown(index == 1)
            if index == 1 then
                timer:ClearAllPoints()
                timer:SetPoint("CENTER", frame:GetParent(), "CENTER", c.timerX, c.timerY)
            end
        end
    end
    -- Give different meters different sample totals, while keeping one clock.
    stage.offset = win.meterType * 3 + (step or 0) * 8
    stage.nextPaint = c.refreshRate
    S.DamageMeterTickMenuPreview(win, 95, stage.offset, true)
end

local tabs = { "General", "Guild", "Trade" }
local function Chat(stage, c, P, step)
    local frame = stage.frame
    local p = stage.parts or P.ChatPreviewPaint.NewParts(frame, tabs, 12)
    stage.parts = p
    p.width = c.windowWidth
    p.sample:ClearAllPoints()
    p.sample:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", c.padding, c.padding)
    p.sample:SetSize(p.width, c.windowHeight)
    for _, line in ipairs(p.messageLines) do line:SetWidth(p.width) end
    stage.lines = P.ChatPreviewText.Lines(c)
    stage.whisper = stage.lines .. "\n" .. P.ChatPreviewText.Whisper()
    p.text = step == 1 and stage.whisper or stage.lines
    S.ChatStylePreviewFonts(p, p.fonts, c)
    S.ChatPaintMenuPreview(p, c)
    S.ChatStopPreviewInputAnimation(p.input, p)
    p.input:SetShown(step == 1)
    P.ChatPreviewText.Apply(stage, c)
    if step then
        local left, right, top, bottom = S.ChatPreviewBounds(p, frame)
        if left then
            frame:SetSize(right - left + 8, top - bottom + 8)
            p.sample:ClearAllPoints()
            p.sample:SetPoint("TOPLEFT", frame, "TOPLEFT", 4 - left, -4 - top)
        end
    end
end

local function Map(stage, c, P, step)
    local frame = stage.frame
    stage.map = P.PaintSetupMinimap(frame, c, step == 1)
    if step then
        local art = stage.map.art
        local padding = max(36, art.width * (c.styleScale / 100 - 1))
        frame:SetSize(art.width + padding, art.height + padding)
    end
end

local function DataBar(stage, c, P, index, step, viewport)
    local data = stage.data
    if not data then
        data = { host = stage.frame, setup = true, slots = {}, maxSlots = Suite.DataTextSlotLimit,
            options = { compact = true, interactive = false } }
        stage.data = data
    end
    P.DataTextsPreview.PaintSetup(data, c, index, viewport)
    if step then
        local width, height = data.sample:GetSize()
        stage.frame:SetSize(width, height)
    end
end

local function Compass(stage, c, slot)
    local tape = stage.tape
    if not tape then
        tape = Suite.Compass.New(stage.frame, false, S.CreateFrame, S.CreateTexture)
        tape.frame:SetPoint("CENTER")
        stage.tape = tape
    end
    Suite.Compass.Layout(tape, slot:GetWidth(), 1 / slot:GetEffectiveScale(), S.GlobalFontPath(), c.accentColor, c.compassStyle)
    Suite.Compass.Paint(tape, 0)
    tape.frame:Show()
end

local function Ready(id)
    local owner = Suite.SuiteCatalog[id].addon
    if id ~= "dataTexts" and not Suite.Client.IsAddOnLoaded(owner) then
        C_AddOns.LoadAddOn(owner)
        if not Suite.Client.IsAddOnLoaded(owner) then return end
    end
    if id == "damageMeter" or id == "battleRes" or id == "navigationHUD" then return true end
    if not Suite.Client.IsAddOnLoaded("MSUF_Suite_Options") then return end
    local P = Suite.Menu.EditorNamespace
    if P.LoadEditors(true) then return P end
end

local function Paint(pool, key, parent, id, c, index, step, slot, viewport)
    local painter = Ready(id)
    if not painter then return end
    local stage = pool[key]
    if not stage then
        stage = { frame = CreateFrame("Frame", nil, parent) }
        pool[key] = stage
    end
    local frame = stage.frame
    frame:ClearAllPoints()
    if slot then
        frame:SetAllPoints(slot)
    else
        frame:SetScale(1)
        frame:SetSize(420, 180)
        frame:SetPoint("CENTER")
    end
    frame:Show()
    if id == "battleRes" then
        local chat = pool.chat
        if c.anchorTarget == 2 and chat and chat.frame:IsShown() then
            local tab = chat.parts.tabs[1]
            slot:ClearAllPoints()
            slot:SetPoint("BOTTOMLEFT", tab, "TOPLEFT", 0, 2)
        end
        local host = S.DrawBattleResPreview(frame, c, nil, { width = slot:GetWidth(), height = slot:GetHeight(), scale = c.scale / 100 })
        host:ClearAllPoints()
        host:SetPoint("CENTER", frame, "CENTER")
        stage.release = S.HideBattleResPreview
    elseif id == "chat" then Chat(stage, c, painter, step)
    elseif id == "navigationHUD" then Compass(stage, c, slot)
    elseif id == "minimap" then Map(stage, c, painter, step)
    elseif id == "dataTexts" then DataBar(stage, c, painter, index, step, viewport)
    else Meter(stage, c, index, step) end
    if step then frame:SetScale(min(1, (parent:GetWidth() - 8) / frame:GetWidth(), (parent:GetHeight() - 4) / frame:GetHeight())) end
    Passive(frame)
    return stage
end

function Panels.Place(scene, layer, slot, rect)
    local key = rect.key
    local index = key:match("^w([1-5])$")
    local bar = key:match("^data([1-5])$")
    local id = index and "damageMeter" or bar and "dataTexts" or key == "compass" and "navigationHUD" or key
    if not index and not bar and id ~= "minimap" and id ~= "chat" and id ~= "battleRes" and id ~= "navigationHUD" then return end
    local c = scene.enabled[id]
    if not c or Suite.InCombat() then return end
    local pool = layer.setupPanels or {}
    layer.setupPanels = pool
    return Paint(pool, key, layer, id, c, tonumber(index or bar), nil, slot, scene.layout)
end

function Panels.Detail(ui, id, c, step)
    local index
    if id == "damageMeter" then
        index = min(c.windowCount, 1 + step)
    elseif id == "dataTexts" then
        for i = 1, 5 do
            if c["bar" .. i .. "Enabled"] then
                if index or step == 0 then index = i break end
                index = i
            end
        end
        if not index then return end
    elseif id ~= "chat" and id ~= "minimap" then return end
    ui.detail:Show()
    ui.current = Paint(ui.stages, id, ui.stage, id, c, index, step, nil, ui.scene.layout)
    return ui.current
end

local function AdvanceMeter(stage, elapsed)
    local win = stage.win
    if not win or not stage.frame:IsShown() then return end
    local due = elapsed >= stage.nextPaint
    if due then stage.nextPaint = elapsed + win.menuConfig.refreshRate end
    if due or win.previewTimerShown or win.menuStyle.headerClock then
        -- An explicit due flag keeps the menu's shared fight and live meters untouched.
        S.DamageMeterTickMenuPreview(win, 95 + elapsed, elapsed + stage.offset, due)
    end
end

function Panels.Advance(pool, elapsed, detail)
    local chat = pool.chat
    if chat and chat.frame:IsShown() then
        local p = chat.parts
        local text = elapsed % 12 >= 5 and chat.whisper or chat.lines
        if p.text ~= text then
            p.text = text
            S.ChatPaintPreviewMessages(p)
        end
    end
    for _, stage in pairs(pool) do AdvanceMeter(stage, elapsed) end
    if detail then AdvanceMeter(detail, elapsed) end
end
