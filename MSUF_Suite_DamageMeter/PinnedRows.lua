local _, P = ...
local S = P.Suite
-- Rows pinned in a meter list (Window.lua D.Render): the own row (showPlayer)
-- and the group total (totalRow).
local D = P.DamageMeter
local M = D.M
local IsSecret = P.NS.IsSecret
local max = math.max
local TYPE = D.TYPE
-- Dps and Hps lead with a rate the API gives no group sum of; Deaths has no amount.
local NO_TOTAL = { [TYPE.Dps] = true, [TYPE.Hps] = true, [TYPE.Deaths] = true }
-- Not the local player, for D.Emphasize to clear a row's own-row stripe.
local NOT_MINE = { isLocalPlayer = false }

-- last: the index found at the window's last paint, tested first; ranks move
-- rarely between paints, so the scan from the top runs only when it moved.
function D.LocalIndex(sources, count, last)
    local source = last and last > 0 and last <= count and sources[last]
    if source then
        local flag = source.isLocalPlayer
        if not IsSecret(flag) and flag == true then return last end
    end
    for i = 1, count do
        local flag = sources[i].isLocalPlayer
        if not IsSecret(flag) and flag == true then return i end
    end
    return 0
end

-- showPlayer can pin the own row into the first or last slot of the list
-- below the total; one extra scroll step keeps the list end reachable while
-- that pin is active.
function D.MaxOffset(win, count)
    local capacity = win.capacity - (M.style.totalRow and win.totalSlot or 0)
    local extra = (M.style.showPlayer and count > capacity and capacity > 1) and 1 or 0
    return max(0, count - capacity + extra)
end

-- 1 when the window's list starts with the total row, else 0.
function D.TotalSlot(win, count)
    local kind = win.meterType
    if not (win.menuStyle or M.style).totalRow or count == 0 or win.capacity < 2 or kind == D.THREAT or NO_TOTAL[kind] then return 0 end
    return 1
end

-- A row turns into the total once. Its memo is cleared, so a source painted
-- into it later repaints everything; row.class false marks the total, since
-- D.PaintSource always stores a class string.
local function StartTotal(row)
    D.ClearMemo(row)
    row.class = ""
    D.RowColors(row, "")
    if row.marked or row.heat then D.Emphasize(row, NOT_MINE, NOT_MINE, TYPE.Deaths) end
    row.class, row.totalText = false, nil
    row.nameText:SetText(S.Text("Total"))
    row.rankText:SetText("")
    D.SetIconShown(row, false)
    if row.columns then
        row.rateText:SetText("")
        row.percentText:SetText("")
    end
    if row.sepShown then
        row.sepShown = nil
        row.separator:Hide()
    end
end

-- The total row in the list's top slot: the session's whole amount on a full
-- plain bar, without rank, share or icon. row.index stays nil, so a click or
-- hover opens nothing. Returns the slots it takes (D.TotalSlot). Callers
-- skip it while M.style.totalRow is off; win.totalSlot then counts as 0.
function D.PaintTotal(win, session, count)
    local top = D.TotalSlot(win, count)
    win.totalSlot = top
    if top == 0 then return 0 end
    local row = win.rows[1]
    if not row then
        row = D.CreateRow(win.body, win, "list")
        win.rows[1] = row
        D.AnchorRow(row, win.body, 1)
    end
    if row.styleGen ~= M.styleGen then D.StyleRow(row) end
    row.index = nil
    if row.class ~= false then StartTotal(row) end
    local handlers = win.menuStyle or D
    handlers.SetBar(row, 1, 1, false, 1)
    local total = D.Num(session.totalAmount)
    local secret = IsSecret(total)
    if secret or total ~= row.totalText then
        row.totalText = not secret and total or nil
        row.valueText:SetText(handlers.AbbreviateInteger(total, secret))
    end
    if win.paintedRows < 1 then row:Show() end
    return 1
end
