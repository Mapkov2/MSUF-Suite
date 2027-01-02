local _, P = ...
local NS, S = P.NS, P.Suite

-- Supplemental alerts from the client's personal loot messages on Forever
-- and Blizzard's personal item-loot-toast event on Retail.
local ID = "lootToastFilter"
local M = { toasts = {}, ids = {}, waiting = {}, waitingCount = 0 }
local MAX_TOASTS = 3
-- The toasts stack down from the top right corner of one host, which MSUF
-- Edit Mode moves and scales.
local TOAST_WIDTH, TOAST_HEIGHT, TOAST_STEP = 258, 48, 53
local STACK_HEIGHT = (MAX_TOASTS - 1) * TOAST_STEP + TOAST_HEIGHT
local SAMPLE_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local BATTLE_PET_CLASS = 17 -- upstream/live Enum.ItemClass.Battlepet
-- kindFilter (MSUF_Suite/Core/Catalog/QualityOfLife.lua).
local ALL_ITEMS, MOUNTS_ONLY, PETS_ONLY, MOUNTS_AND_PETS = 1, 2, 3, 4

-- At most this many item IDs of the chosen list count (itemIDs).
local MAX_IDS = 100

local function MakeToast(host, index)
    local frame = CreateFrame("Frame", nil, host)
    frame:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
    frame:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -(index - 1) * TOAST_STEP)
    frame:EnableMouse(true)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.055, 0.065, 0.08, 0.94)
    local accent = frame:CreateTexture(nil, "ARTWORK")
    accent:SetSize(3, 48)
    accent:SetPoint("LEFT", 0, 0)
    accent:SetColorTexture(0.9, 0.71, 0.24, 1)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    S.PrepareIconTexture(icon, true)
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", 8, 0)
    frame.icon, frame.bg, frame.accent = icon, bg, accent
    local name = frame:CreateFontString(nil, "OVERLAY")
    name:SetFontObject(GameFontHighlightSmall)
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    name:SetWidth(182)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    frame.name = name
    local count = frame:CreateFontString(nil, "OVERLAY")
    count:SetFontObject(GameFontNormalSmall)
    count:SetPoint("BOTTOMRIGHT", -7, 5)
    frame.count = count
    frame:SetScript("OnEnter", function(self)
        if not self.link or NS.Safety.IsForbidden(_G.GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    frame:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    frame:Hide()
    return frame
end

local ItemArrived

-- STYLE > Shapes: a toast's fill and accent clipped to the loot shape and its icon shaped, when it is made and
-- on refresh; a loot only fills it.
local function Shape(frame)
    local _, mask = S.QoLShapePanel("loot", frame, frame.bg, frame.accent)
    frame.gradientMask = mask
    S.QoLShapeIcon("loot", frame, frame.icon)
end

-- An item the client has no data for yet: its toast waits for
-- GET_ITEM_INFO_RECEIVED of that item and is filtered and shown then, once.
local function Wait(self, itemLink, quantity)
    local itemID = C_Item.GetItemInfoInstant(itemLink)
    if not S.Finite(itemID) then return end
    local bucket = self.waiting[itemID]
    if bucket then
        for _, pending in ipairs(bucket) do
            if pending.link == itemLink then
                pending.quantity = pending.quantity + quantity
                return
            end
        end
    end
    if self.waitingCount >= MAX_TOASTS then return end
    if not bucket then
        bucket = {}
        self.waiting[itemID] = bucket
    end
    bucket[#bucket + 1] = { link = itemLink, quantity = quantity }
    self.waitingCount = self.waitingCount + 1
    if self.waitingCount == 1 then self.context:Event("GET_ITEM_INFO_RECEIVED", ItemArrived) end
end

local function StopWaiting(self)
    for itemID in pairs(self.waiting) do self.waiting[itemID] = nil end
    self.waitingCount = 0
    self.context:RemoveEvent("GET_ITEM_INFO_RECEIVED")
end

-- Reserve separate lines for the label and the amount on a stacked drop.
-- At small layout scales, increase the type without enlarging the hitbox.
local function PositionLabel(frame, stacked)
    local y = stacked and frame.presetSize and 9 or 0
    if frame.labelOffset == y then return end
    frame.labelOffset = y
    frame.name:ClearAllPoints()
    frame.name:SetPoint("LEFT", frame.icon, "RIGHT", 8, y)
end

local function ToastText(frame, c, size)
    if not S.QoLTextChanged(frame, c) and frame.presetSize == size and frame.suiteFont == c.suiteFont then return end
    local name, count = frame.name, frame.count
    if c.suiteFont then
        if not frame.suiteFont then
            frame.nameShadow, frame.countShadow = { name:GetShadowColor() }, { count:GetShadowColor() }
            frame.nameOffset, frame.countOffset = { name:GetShadowOffset() }, { count:GetShadowOffset() }
        end
        local font = S.ResolveFont(c.font) or S.GlobalFontPath()
        S.QoLStyleText(name, c, font, size or 12)
        S.QoLStyleText(count, c, font, size and size - 2 or 11)
    else
        if size then
            local font = S.GlobalFontPath()
            S.SetFont(name, font, size, "")
            S.SetFont(count, font, size - 2, "")
        elseif frame.presetSize or frame.suiteFont then
            name:SetFontObject(GameFontHighlightSmall)
            count:SetFontObject(GameFontNormalSmall)
        end
        if frame.suiteFont then
            name:SetShadowColor(unpack(frame.nameShadow))
            count:SetShadowColor(unpack(frame.countShadow))
            name:SetShadowOffset(unpack(frame.nameOffset))
            count:SetShadowOffset(unpack(frame.countOffset))
        end
    end
    frame.presetSize, frame.suiteFont = size, c.suiteFont
end

local function PaintToast(frame, style, config)
    local size = (config.look or 1) >= 6 and math.min(18, math.max(13, math.ceil(1050 / config.scale))) or nil
    ToastText(frame, config, size)
    PositionLabel(frame, false)
    local r, g, b = S.RGB(config.backgroundColor ~= "" and config.backgroundColor or style.background)
    NS.PaintHUDBackground(frame.bg, NS.HUDBackgroundPath(config.backgroundTexture), r, g, b, config.backgroundOpacity / 100)
    NS.PaintSurfaceGradient(frame, frame.bg, config, config.backgroundOpacity / 100, frame.gradientMask)
    S.QoLColor(frame.accent, style.accent)
    frame.name:SetTextColor(S.RGB(config.textColor ~= "" and config.textColor or style.text))
    frame.count:SetTextColor(S.RGB(config.countColor ~= "" and config.countColor or style.muted))
end

local function Dismiss(frame)
    frame:Hide()
    frame.link, frame.quantity = nil, nil
end

local function Present(self, frame)
    local c = self.config
    if not frame:IsShown() then
        frame:SetAlpha(0)
        frame:Show()
    end
    NS.HUDVisibility.Fade(frame, 1, c.fadeIn)
    self.context:After(c.displaySeconds or 5, frame.expire)
end

-- Each slot owns a single restartable deadline and one reusable animation.
local function Slot(self, index)
    local frame = self.toasts[index]
    if not frame then
        frame = MakeToast(self.host, index)
        Shape(frame)
        frame.expire = function()
            NS.HUDVisibility.Fade(frame, 0, self.config.fadeOut, Dismiss)
        end
        self.toasts[index] = frame
    end
    return frame
end

local function SetQuantity(frame, quantity)
    frame.quantity = quantity
    PositionLabel(frame, quantity > 1)
    frame.count:SetText(quantity > 1 and "x" .. quantity or "")
end

local function ReadGoals(source)
    local goals, count = {}, 0
    if not S.PublicText(source) then return goals end
    for entry in source:gmatch("[^,;\n]+") do
        local id, amount = entry:match("^%s*(%d+)%s*:%s*(%d+)%s*$")
        id, amount = tonumber(id), tonumber(amount)
        if id and id > 0 and id <= 2147483647 and amount > 0 and amount <= 1000000 then
            if not goals[id] then count = count + 1 end
            goals[id] = amount
            if count == MAX_IDS then break end
        end
    end
    return goals
end

local function PaintGoal(self, frame, itemID, gained)
    local goal = self.goals[itemID]
    if not goal then return end
    local total = C_Item.GetItemCount(itemID)
    if not S.Finite(total) or total < 0 then return end
    PositionLabel(frame, true)
    frame.count:SetText(S.Text("%d / %d", true):format(total, goal))
    if not self.config.goalSound or total < goal or total - gained >= goal then return end
    local now, last = GetTime(), self.goalSoundAt[itemID]
    if last and now - last < 1 then return end
    self.goalSoundAt[itemID] = now
    PlaySound(SOUNDKIT.UI_WORLDQUEST_COMPLETE)
end

local function MergeToast(self, itemLink, quantity, itemID)
    for _, frame in ipairs(self.toasts) do
        if frame.link == itemLink and frame.quantity then
            SetQuantity(frame, frame.quantity + quantity)
            PaintGoal(self, frame, itemID, quantity)
            Present(self, frame)
            return true
        end
    end
    return false
end

local function ShowToast(self, itemLink, quantity, arrived)
    local itemID, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemLink)
    if not S.Finite(itemID) then return end
    local goal = self.goals[itemID]
    if MergeToast(self, itemLink, quantity, itemID) then return end
    local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemLink)
    if not arrived and S.Public(name) and name == nil then return Wait(self, itemLink, quantity) end
    local minQuality = self.config.minQuality
    if not S.Finite(minQuality) then minQuality = 4 end
    if not S.PublicText(name) or not S.Finite(icon) then return end
    if not goal and (not S.Finite(quality) or quality < minQuality or next(self.ids) and not self.ids[itemID]) then return end
    local filter = self.config.kindFilter or ALL_ITEMS
    if not goal and filter ~= ALL_ITEMS then
        local mount, pet = false, false
        if filter ~= PETS_ONLY then
            local mountID = C_MountJournal.GetMountFromItem(itemID)
            mount = S.Finite(mountID) and mountID > 0
        end
        if filter ~= MOUNTS_ONLY then
            pet = S.Finite(classID) and classID == BATTLE_PET_CLASS
            if not pet then
                local species = C_PetJournal.GetPetInfoByItemID(itemID)
                pet = S.Public(species) and species ~= nil and species ~= false
            end
        end
        if (filter == MOUNTS_ONLY and not mount) or (filter == PETS_ONLY and not pet)
            or (filter == MOUNTS_AND_PETS and not (mount or pet)) then return end
    end
    self.nextIndex = (self.nextIndex or 0) % MAX_TOASTS + 1
    local frame = Slot(self, self.nextIndex)
    PaintToast(frame, S.QoLStyle(self.config), self.config)
    frame.link = itemLink
    frame.icon:SetTexture(icon)
    frame.name:SetText(name)
    SetQuantity(frame, quantity)
    PaintGoal(self, frame, itemID, quantity)
    Present(self, frame)
end

-- Retail can report the same drop through both the native toast and chat.
-- A bag update settles the carried count; the one-shot timer covers loot
-- with no delayed bag event. Only an item with a configured goal uses this.
local function FlushGoals(self)
    self.context:RemoveEvent("BAG_UPDATE_DELAYED")
    self.context:Cancel(FlushGoals)
    local pending = self.pendingGoals
    self.pendingGoals = {}
    for _, drop in pairs(pending) do
        ShowToast(self, drop.link, math.max(drop.native, drop.chat))
    end
end

local function ReceiveLoot(self, itemLink, quantity, native)
    local id = C_Item.GetItemInfoInstant(itemLink)
    if not S.Finite(id) then return end
    if not self.goals[id] then
        if native or NS.Client.isForever then ShowToast(self, itemLink, quantity) end
        return
    end
    if not next(self.pendingGoals) then
        self.context:Event("BAG_UPDATE_DELAYED", FlushGoals)
        self.context:After(.3, FlushGoals)
    end
    local drop = self.pendingGoals[id] or { link = itemLink, native = 0, chat = 0 }
    local channel = native and "native" or "chat"
    drop[channel] = drop[channel] + quantity
    self.pendingGoals[id] = drop
end

ItemArrived = function(self, _, itemID, success)
    local bucket = S.Finite(itemID) and self.waiting[itemID]
    if not bucket then return end
    self.waiting[itemID] = nil
    self.waitingCount = self.waitingCount - #bucket
    if self.waitingCount == 0 then self.context:RemoveEvent("GET_ITEM_INFO_RECEIVED") end
    if not S.Public(success) or success ~= true then return end
    for _, pending in ipairs(bucket) do
        ShowToast(self, pending.link, pending.quantity, true)
    end
end

local function HideAll(self)
    for _, frame in ipairs(self.toasts) do
        self.context:Cancel(frame.expire)
        NS.HUDVisibility.Fade(frame, 1)
        Dismiss(frame)
    end
end

-- MSUF Edit Mode shows every slot with a sample, to place and scale the stack.
local function ShowSamples(self)
    local style = S.QoLStyle(self.config)
    for index = 1, MAX_TOASTS do
        local frame = Slot(self, index)
        PaintToast(frame, style, self.config)
        frame.icon:SetTexture(SAMPLE_ICON)
        frame.name:SetText(S.Text("Filtered loot notice"))
        frame.count:SetText("")
        frame:Show()
    end
end

-- The options canvas simulates a loot event with known item facts. It shares the live toast
-- construction and colors, without starting an expiry timer, playing a sound or waiting for item data.
function S.DrawLootToastFilterPreview(parent, config, item, onScreen)
    local host = parent.suiteLootNoticeSample
    if not host then
        host = S.CreateFrame("Frame", nil, parent)
        host.toast = MakeToast(host, 1)
        host.toast:EnableMouse(false)
        parent.suiteLootNoticeSample = host
    end
    host:SetSize(TOAST_WIDTH, onScreen and STACK_HEIGHT or TOAST_HEIGHT)
    local ids, goals = S.QoLParseIDs(config.itemIDs, MAX_IDS), ReadGoals(config.itemGoals)
    local filter, goal = config.kindFilter, goals[item.id]
    local kind = filter == ALL_ITEMS or filter == MOUNTS_ONLY and item.kind == "mount"
        or filter == PETS_ONLY and item.kind == "pet" or filter == MOUNTS_AND_PETS and (item.kind == "mount" or item.kind == "pet")
    local shown = goal ~= nil or kind and item.quality >= config.minQuality and (not next(ids) or ids[item.id] == true)
    host:SetShown(shown)
    if shown then
        local toast = host.toast
        PaintToast(toast, S.QoLStyle(config), config)
        Shape(toast)
        toast.icon:SetTexture(item.icon or SAMPLE_ICON)
        toast.name:SetText(item.name)
        SetQuantity(toast, item.quantity)
        if goal then
            PositionLabel(toast, true)
            toast.count:SetText(S.Text("%d / %d", true):format(math.min(item.quantity, goal), goal))
        end
        toast:Show()
    end
    return host
end

local function LootToast(self, _, kind, itemLink, quantity, _, _, personal)
    if not self.active or not S.Public(kind) or kind ~= "item"
        or not S.Public(personal) or personal ~= true
        or not S.PublicText(itemLink) or not S.Finite(quantity)
        or quantity < 1 then return end
    ReceiveLoot(self, itemLink, quantity, true)
end

local function Escape(text)
    return (text:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"))
end

-- The localized stack message may put its quantity before the hyperlink.
local function LootPattern(format)
    if not S.PublicText(format) then return end
    local parts = { "^" }
    local cursor, fields, linkIndex = 1, 0, nil
    while true do
        local first, last, kind = format:find("%%%d*%$?([sd])", cursor)
        if not first then break end
        fields = fields + 1
        parts[#parts + 1] = Escape(format:sub(cursor, first - 1))
        parts[#parts + 1] = kind == "s" and "(.+)" or "(%d+)"
        if kind == "s" then linkIndex = fields end
        cursor = last + 1
    end
    parts[#parts + 1] = Escape(format:sub(cursor)) .. "$"
    if linkIndex and fields <= 2 then return table.concat(parts), linkIndex end
end

local function ChatLoot(self, _, message)
    if not self.active or not S.PublicText(message) or not message:find("|Hitem:", 1, true) then return end
    local link, count
    if self.lootMultiple then
        local first, second = message:match(self.lootMultiple)
        if self.lootLinkIndex == 1 then link, count = first, tonumber(second)
        else
            link, count = second, tonumber(first)
        end
    end
    if not link and self.lootSingle then link, count = message:match(self.lootSingle), 1 end
    if link and count and count > 0 then ReceiveLoot(self, link, count, false) end
end

local function SyncGoals(self)
    if self.pendingGoals and next(self.pendingGoals) then
        self.context:RemoveEvent("BAG_UPDATE_DELAYED")
        self.context:Cancel(FlushGoals)
    end
    self.goals, self.goalSoundAt, self.pendingGoals = ReadGoals(self.config.itemGoals), {}, {}
    if NS.Client.isForever or next(self.goals) then
        self.lootSingle = LootPattern(LOOT_ITEM_SELF)
        self.lootMultiple, self.lootLinkIndex = LootPattern(LOOT_ITEM_SELF_MULTIPLE)
        self.context:Event("CHAT_MSG_LOOT", ChatLoot)
    else
        self.context:RemoveEvent("CHAT_MSG_LOOT")
    end
end

function M:Enable()
    self.host = self.host or CreateFrame("Frame", nil, UIParent)
    self.host:SetSize(TOAST_WIDTH, STACK_HEIGHT)
    S.PlaceHost(self.host, self.config)
    self.ids = S.QoLParseIDs(self.config.itemIDs, MAX_IDS)
    SyncGoals(self)
    if not NS.Client.isForever then self.context:Event("SHOW_LOOT_TOAST", LootToast) end
    if S.editMode then ShowSamples(self) end
end

function M:Refresh()
    self.ids = S.QoLParseIDs(self.config.itemIDs, MAX_IDS)
    SyncGoals(self)
    S.PlaceHost(self.host, self.config)
    local style = S.QoLStyle(self.config)
    for _, frame in ipairs(self.toasts) do
        PaintToast(frame, style, self.config)
        Shape(frame)
    end
    HideAll(self)
    StopWaiting(self)
    if S.editMode then ShowSamples(self) end
end

function M:HideEditPreview()
    HideAll(self)
end

function M:Disable()
    self.context:RemoveEvent("CHAT_MSG_LOOT")
    self.context:RemoveEvent("SHOW_LOOT_TOAST")
    self.context:RemoveEvent("BAG_UPDATE_DELAYED")
    if self.pendingGoals and next(self.pendingGoals) then self.context:Cancel(FlushGoals) end
    self.pendingGoals = {}
    HideAll(self)
    StopWaiting(self)
    self.ids = {}
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "notices", {
        label = "Filtered loot notice", order = 652,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return NS.AnchorPoints[self.config.point] or "TOPRIGHT" end,
        quickPosition = true, historyKeys = { "scale" },
        sizeKeys = { "scale" },
    })
end

S.Install(ID, M)
