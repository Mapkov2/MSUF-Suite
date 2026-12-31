local _, NS = ...
local S = NS.Suite
local Art = { MAX_NOTICES = 4 }
NS.QuestProgressArt = Art

local WHITE = "Interface\\Buttons\\WHITE8X8"
local EDGES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }

local function MakeBorder(row, createTexture)
    local border = {}
    for i, point in ipairs(EDGES) do
        local edge = createTexture(row, nil, "ARTWORK")
        if i <= 2 then
            edge:SetPoint(point .. "LEFT", row, point .. "LEFT")
            edge:SetPoint(point .. "RIGHT", row, point .. "RIGHT")
        else
            edge:SetPoint("TOP" .. point, row, "TOP" .. point)
            edge:SetPoint("BOTTOM" .. point, row, "BOTTOM" .. point)
        end
        edge:Hide()
        border[i] = edge
    end
    return border
end

local function FontString(row, createFontString, align)
    local text = createFontString(row, nil, "OVERLAY")
    text:SetJustifyH(align)
    text:SetWordWrap(false)
    return text
end

-- The HUD notice and the menu sample use the same regions and painting.
-- The caller supplies the frame and owns its input and visibility lifecycle.
function Art.Build(row, createTexture, createFontString, createFrame)
    row.background = createTexture(row, nil, "BACKGROUND")
    row.background:SetAllPoints()
    row.stripe = createTexture(row, nil, "ARTWORK")
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.stripe:SetWidth(3)
    row.border = MakeBorder(row, createTexture)
    row.label = FontString(row, createFontString, "LEFT")
    row.count = FontString(row, createFontString, "RIGHT")
    row.quest = FontString(row, createFontString, "LEFT")
    row.bar = createFrame("StatusBar", nil, row)
    row.bar:SetStatusBarTexture(WHITE)
    row.track = createTexture(row.bar, nil, "BACKGROUND")
    row.track:SetAllPoints()
    row.pulse = row.count:CreateAnimationGroup()
    local alpha = row.pulse:CreateAnimation("Alpha")
    alpha:SetFromAlpha(.4)
    alpha:SetToAlpha(1)
    alpha:SetDuration(.2)
end

local function Surface(row, c, hasCard, r, g, b)
    local br, bg, bb = NS.RGB(c.backgroundColor)
    NS.PaintHUDBackground(row.background, NS.HUDBackgroundPath(c.backgroundTexture), br, bg, bb, c.backgroundOpacity / 100)
    row.background:SetShown(hasCard)
    NS.PaintSurfaceGradient(row, row.background, c, hasCard and c.backgroundOpacity / 100 or 0)
    row.stripe:SetColorTexture(r, g, b, 1)
    row.stripe:SetShown(hasCard and c.showAccent)
    local er, eg, eb = NS.RGB(c.borderColor)
    for i, edge in ipairs(row.border) do
        if i <= 2 then edge:SetHeight(c.borderSize) else edge:SetWidth(c.borderSize) end
        edge:SetColorTexture(er, eg, eb, c.borderOpacity / 100)
        edge:SetShown(hasCard and c.showBorder)
    end
end

local function PlaceText(row, c, item, title, inset, top, mainHeight, r, g, b)
    local font = NS.ResolveFont(c.font)
    local count = item.required and (item.current .. " / " .. item.required)
        or item.complete and item.parsed and NS.Text("COMPLETE") or ""
    local showingCount = c.showCount and count ~= ""
    S.SetStyledFont(row.count, font, c.countSize, NS.HUDTextArgs(c))
    row.count:SetText(count)
    row.count:SetTextColor(r, g, b)
    row.count:SetShown(showingCount)
    row.count:ClearAllPoints()
    row.count:SetPoint("TOPRIGHT", row, "TOPRIGHT", -inset, -top - (mainHeight - c.countSize) / 2)

    S.SetStyledFont(row.label, font, c.textSize, NS.HUDTextArgs(c))
    row.label:SetText(item.label)
    row.label:SetTextColor(NS.RGB(c.textColor))
    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -top - (mainHeight - c.textSize) / 2)
    local available = c.width - inset * 2 - (showingCount and (row.count:GetStringWidth() + 8) or 0)
    row.label:SetWidth(math.max(1, available))

    S.SetStyledFont(row.quest, font, c.questTitleSize, NS.HUDTextArgs(c))
    row.quest:SetText(title or "")
    row.quest:SetTextColor(NS.RGB(c.questTitleColor))
    row.quest:SetShown(title ~= nil)
    row.quest:ClearAllPoints()
    row.quest:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -top - mainHeight - 3)
    row.quest:SetWidth(c.width - inset * 2)
end

local function PaintBar(row, c, item, shown, inset, bottom, r, g, b, motion, previous)
    row.bar:SetShown(shown)
    if not shown then return end
    row.bar:ClearAllPoints()
    row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", inset, bottom)
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -inset, bottom)
    row.bar:SetHeight(c.barHeight)
    local tr, tg, tb = NS.RGB(c.barTrackColor)
    NS.PaintHUDBackground(row.track, NS.HUDBackgroundPath(c.trackTexture), tr, tg, tb, c.trackOpacity / 100)
    row.bar:SetMinMaxValues(0, item.required)
    row.bar:SetStatusBarColor(r, g, b)
    local ease = motion and Enum.StatusBarInterpolation.ExponentialEaseOut
    if ease then row.bar:SetValue(previous or 0) end
    row.bar:SetValue(math.min(item.current, item.required), ease or nil)
end

function Art.Paint(row, c, item, motion, previous)
    local hasCard, compact = c.cardStyle ~= 3, c.cardStyle == 2
    local inset, pad = compact and 9 or 13, compact and 5 or 8
    if not hasCard then inset, pad = 4, 3 end
    local r, g, b = NS.RGB(item.complete and c.completeColor or c.progressColor)
    local title = c.showQuestTitle and item.questTitle or nil
    local bar = hasCard and c.showBar and item.required ~= nil
    local main = c.showCount and math.max(c.textSize, c.countSize) or c.textSize
    local height = pad * 2 + main + 1
        + (title and c.questTitleSize + 3 or 0) + (bar and c.barHeight + 4 or 0)
    row:SetSize(c.width, height)
    Surface(row, c, hasCard, r, g, b)
    PlaceText(row, c, item, title, inset, pad, main, r, g, b)
    PaintBar(row, c, item, bar, inset, pad, r, g, b, motion, previous)
    row.pulse:Stop()
    if motion and row.count:IsShown() then row.pulse:Play() end
end

local function CreateFade(frame, from, to, duration, finished)
    local group = frame:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    alpha:SetDuration(duration)
    group:SetScript("OnFinished", finished)
    return group
end

function Art.CreateFades(frame, onLeave)
    local enter = CreateFade(frame, 0, 1, .22, function() frame:SetAlpha(1) end)
    return enter, CreateFade(frame, 1, 0, .36, onLeave)
end

function Art.PlaySound(config, completed, ready)
    if not ready and (config.sound == 1 or (config.sound == 2 and not completed)) then return end
    local choice = ready and config.readyTone or completed and config.objectiveTone or config.progressTone
    if choice == 2 then return end
    local key = choice == 3 and "IG_MAINMENU_OPTION_CHECKBOX_ON" or choice == 4 and "UI_WORLDQUEST_COMPLETE"
        or choice == 5 and "READY_CHECK" or ready and "READY_CHECK" or completed and "UI_WORLDQUEST_COMPLETE"
        or "IG_MAINMENU_OPTION_CHECKBOX_ON"
    local kit = SOUNDKIT[key]
    if NS.Finite(kit) then PlaySound(kit) end
end
