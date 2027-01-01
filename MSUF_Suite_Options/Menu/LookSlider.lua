local _, P = ...
-- The look column's slider box (Menu/LookPage.lua): the Cooldown manager's scale and zoom above its cards, STYLE >
-- Shapes' Roundness and Slant strength. The setting's name, its value in the accent colour and a plain slider
-- (track, fill, thumb) on whole steps; with ticks, a mark per step and the first and last choice under its ends.
-- The host owns drag batching and Undo. Keep the label with the thumb while a write is pending.
local Page, Suite, T, Tr = P.LookPage, P.Suite, P.T, P.Tr
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
local THUMB_W = 10

-- A mark under the thumb's centre at each step (the thumb travels the slider's width less its own).
local function PlaceTicks(slider)
    local ticks = slider.ticks
    local travel = (slider:GetWidth() or 0) - THUMB_W
    for index, tick in ipairs(ticks) do
        tick:ClearAllPoints()
        tick:SetPoint("TOP", slider, "LEFT", THUMB_W / 2 + travel * (index - 1) / (#ticks - 1), -4)
    end
end

local function Ticks(box, slider, rule, count)
    local color = T.colors.border
    slider.ticks = {}
    for index = 1, count do
        local tick = slider:CreateTexture(nil, "BACKGROUND")
        tick:SetSize(1, 5)
        tick:SetColorTexture(color[1], color[2], color[3], 1)
        slider.ticks[index] = tick
    end
    slider:SetScript("OnSizeChanged", PlaceTicks)
    PlaceTicks(slider)
    for index, point in ipairs({ "LEFT", "RIGHT" }) do
        local name = T.Font(box, "GameFontHighlightSmall", "", T.colors.muted, "caption")
        name:SetPoint("TOP" .. point, slider, "BOTTOM" .. point, 0, -6)
        P.SetTranslatedText(name, Tr(rule.choices[index == 1 and 1 or count]))
    end
end

-- The track, the white thumb and the accent fill up to it.
local function Track(slider)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(unpack(T.colors.border))
    track:SetPoint("LEFT", slider, "LEFT")
    track:SetPoint("RIGHT", slider, "RIGHT")
    track:SetHeight(4)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(THUMB_W, 12)
    thumb:SetColorTexture(1, 1, 1, 1)
    slider:SetThumbTexture(thumb)
    local fill = slider:CreateTexture(nil, "ARTWORK")
    fill:SetColorTexture(unpack(T.colors.accent))
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetPoint("RIGHT", thumb, "CENTER")
    fill:SetHeight(4)
end

-- spec: id and key (a catalog rule: a number with min, max and step, or a choice), page (of the undo step and the
-- control); text(value): the value's text (default its choice name); info(box): a frame beside the value, refreshed
-- with it; ticks: the step marks and end names; scope: the undo step's scope (default the Suite's own; false: one
-- step over every addon, for a drag that also moves MSUF's frames).
function Page.Slider(ctx, parent, spec)
    local id, key = spec.id, spec.key
    local rule = P.catalog[id].rules[key]
    local min, max = rule.min or 1, rule.max or #rule.choices
    local text = spec.text or function(current) return Tr(rule.choices[current]) end
    local box = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    T.ApplyBackdrop(box, T.colors.panel, T.colors.borderSoft)
    local title = T.Font(box, "GameFontNormal", "", T.colors.title)
    local value = T.Font(box, "GameFontNormal", "", T.colors.accent)
    value:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -8)
    title:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -8)
    box.info = spec.info and spec.info(box)
    if box.info then box.info:SetPoint("RIGHT", value, "LEFT", -8, 0) end
    title:SetPoint("RIGHT", box.info or value, "LEFT", -6, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    P.SetTranslatedText(title, Tr(rule.label))
    local slider = PixelLayoutRegion(CreateFrame("Slider", nil, box))
    local bottom = spec.ticks and 22 or 4
    slider:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 12, bottom)
    slider:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -12, bottom)
    slider:SetHeight(20)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(min, max)
    slider:SetValueStep(rule.step or 1)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouse(true)
    Track(slider)
    if spec.ticks then Ticks(box, slider, rule, max - min + 1) end
    box.slider, box.text = slider, value
    local shown
    local function ShowValue()
        -- The setter may already have rejected or clamped the event value.
        local number = slider:GetValue()
        if not Suite.Public(number) or type(number) ~= "number" then return end
        number = math.floor(number + .5)
        if shown == number then return end
        shown = number
        value:SetText(text(number))
    end
    function box:Refresh()
        if slider._msuf2RefreshFromModel then
            slider:_msuf2RefreshFromModel()
        else
            self.syncing = true
            slider:SetValue(P.Get(id, key))
            self.syncing = nil
        end
        ShowValue()
        if self.info then self.info:Refresh() end
    end
    local function Set(number)
        if box.syncing or not Suite.Public(number) or type(number) ~= "number" then return end
        if P.Combat() then return box:Refresh() end
        number = math.floor(number + .5)
        if number ~= P.Get(id, key) then P.Set(id, key, number) end
        box:Refresh()
    end
    P.HM.SkipHistoryCheckpoint(slider)
    -- One undo transaction for the entire drag.
    local bind = Suite.HostBridge.MenuAction(P.M, "BindSlider")
    if bind then
        local meta = P.Meta(spec.page, id, key, "setting")
        meta.historyScope = spec.scope == nil and "provider:MSUF_Suite" or spec.scope
        meta.historySource = "suite:" .. id .. "." .. key
        function slider:GetText() return title:GetText() end
        bind(ctx, slider, function() return P.Get(id, key) end, Set, meta)
    else
        slider:SetScript("OnValueChanged", function(_, number) Set(number) end)
    end
    slider:HookScript("OnValueChanged", ShowValue)
    return box
end
