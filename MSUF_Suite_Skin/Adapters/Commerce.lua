local _, NS = ...

-- Deep clean-room skins for Blizzard Mail and Auction House. Exact fields and
-- ScrollBox paths are verified against Gethe/wow-ui-source upstream/live at
-- 710f59e457317676c0f699e6addaf2c405c2a1a4. Blizzard scripts, anchors,
-- attributes, semantic icons/highlights and data providers stay untouched.
local Commerce = {
    owners = {},
    groups = {},
    scrollBoxes = setmetatable({}, { __mode = "k" }),
}
NS.Commerce = Commerce

local Safety = NS.Safety
local Field = Safety.Field
local Kit = NS.AdapterKit
local Fade = Kit.Fade
local SurfaceSpec = Kit.SurfaceSpec

local DEFAULT_OWNER = "blizzardWindows"
local AUCTION_ADDON = "Blizzard_AuctionHouseUI"
local MAIL_ROW_COUNT = 7
local MAIL_ATTACHMENT_COUNT = 16
-- MailFrame.xml on Forever (734f0653) and Retail (ab5cb850). Send slots
-- draw this unnamed stone backing independently of the normal item texture.
local MAIL_SLOT_BACKGROUND = 130862
local MAIL_SLOT_PATH = "interface\\buttons\\ui-slot-background"
local mailActions = {
    InboxFrame = { "OpenAllMail" },
    SendMailFrame = { "SendMailMailButton", "SendMailCancelButton" },
    OpenMailFrame = { "OpenMailReplyButton", "OpenMailDeleteButton", "OpenMailCancelButton", "OpenMailReportSpamButton" },
}
local mailButtonSlices = { "Left", "Middle", "Right" }

local auctionPanelPaths = {
    { "CategoriesList" },
    { "BrowseResultsFrame", "ItemList" },
    { "WoWTokenResults" },
    { "CommoditiesBuyFrame", "BuyDisplay" },
    { "CommoditiesBuyFrame", "ItemList" },
    { "ItemBuyFrame", "ItemDisplay" },
    { "ItemBuyFrame", "ItemList" },
    { "ItemSellFrame" },
    { "ItemSellList" },
    { "CommoditiesSellFrame" },
    { "CommoditiesSellList" },
    { "WoWTokenSellFrame" },
    { "AuctionsFrame", "SummaryList" },
    { "AuctionsFrame", "ItemDisplay" },
    { "AuctionsFrame", "AllAuctionsList" },
    { "AuctionsFrame", "BidsList" },
    { "AuctionsFrame", "ItemList" },
    { "AuctionsFrame", "CommoditiesList" },
    { "BuyDialog" },
}

local auctionScrollPaths = {
    { "CategoriesList", "ScrollBox", kind = "category" },
    { "BrowseResultsFrame", "ItemList", "ScrollBox", kind = "item" },
    { "CommoditiesBuyFrame", "ItemList", "ScrollBox", kind = "item" },
    { "ItemBuyFrame", "ItemList", "ScrollBox", kind = "item" },
    { "ItemSellList", "ScrollBox", kind = "item" },
    { "CommoditiesSellList", "ScrollBox", kind = "item" },
    { "AuctionsFrame", "SummaryList", "ScrollBox", kind = "summary" },
    { "AuctionsFrame", "AllAuctionsList", "ScrollBox", kind = "item" },
    { "AuctionsFrame", "BidsList", "ScrollBox", kind = "item" },
    { "AuctionsFrame", "ItemList", "ScrollBox", kind = "item" },
    { "AuctionsFrame", "CommoditiesList", "ScrollBox", kind = "item" },
}

local mailStationery = {
    "SendStationeryBackgroundLeft", "SendStationeryBackgroundRight",
    "OpenStationeryBackgroundLeft", "OpenStationeryBackgroundRight",
    "SendMailHorizontalBarLeft", "SendMailHorizontalBarLeft2",
    "OpenMailHorizontalBarLeft",
}

local CARD_SPEC = SurfaceSpec("card", 4, 0)
local MAIL_BODY_SPEC = SurfaceSpec("panel", 4, 0)
MAIL_BODY_SPEC.opaqueFill = true
MAIL_BODY_SPEC.keepGlassFill = true
local POPUP_SPEC = SurfaceSpec("popup", 8, 0)
local ROW_SPEC = SurfaceSpec("card", 4, 1, true)
local CATEGORY_ROW_SPEC = SurfaceSpec("navigation", 4, 1, true)
local ATTACHMENT_SPEC = SurfaceSpec("input", 4, 1)

local MAIL_INPUT_SPEC = { role = "input", regions = { "Left", "Middle", "Right" } }
local SEARCH_SPEC = {}
local BUTTON_SPEC = {}
local MAIL_BUTTON_SPEC = { allowImplicitProtected = true }
local TAB_SPEC = {}

local function Group(owner)
    local state = Commerce.groups[owner]
    if not state then
        state = {
            owner = owner,
            surfaces = Kit.WeakSet(),
        }
        Commerce.groups[owner] = state
    end
    state.active = true
    return state
end

local function SkinPanel(group, target, spec)
    if not target then return false end
    Fade(group, Field(target, "Background"))
    Fade(group, Field(target, "Bg"))
    Kit.FadeNineSlice(group, Field(target, "NineSlice"))
    return Kit.Attach(group, target, spec or CARD_SPEC)
end

local function FadeMatchingRegion(region, group, texture)
    if NS.Safety.Read(region, "GetTexture") == texture then
        Fade(group, region)
    end
end

-- Fades every direct region of frame drawn with the same texture as sample.
local function FadeMatchingTexture(group, frame, sample)
    local texture = NS.Safety.Read(sample, "GetTexture")
    if texture ~= nil then
        Kit.ForEachRegion(frame, FadeMatchingRegion, group, texture)
    end
end

local function SkinMailRow(group, row)
    if not row then return false end
    -- MailItemTemplate's direct textures are its two parchment borders and
    -- divider. The item/COD icon is a child CheckButton and is preserved.
    Kit.FadeTextures(group, row)
    return Kit.Attach(group, row, ROW_SPEC)
end

local function FadeSendSlotBacking(region, group)
    if Safety.Read(region, "GetDrawLayer") ~= "BACKGROUND" then return end
    local texture = Safety.Read(region, "GetTexture")
    if texture == MAIL_SLOT_BACKGROUND or type(texture) == "string" and texture:lower() == MAIL_SLOT_PATH then
        Fade(group, region)
    end
end

local function SkinMailAttachment(group, globalName, sendSlot)
    local button = _G[globalName]
    if not button then return end
    local first = not group.surfaces[button]
    if Kit.Ensure(group, button, ATTACHMENT_SPEC) and first then
        if sendSlot then Kit.ForEachRegion(button, FadeSendSlotBacking, group)
        else Fade(group, Field(_G, globalName .. "Slot")) end
    end
end

local function SkinMailAction(group, parentOwner, parent, button)
    if not Kit.ParentIs(button, parent) or not Safety.CanCreateRegions(button, true) then return end
    local owner = NS.ControlSkin.GetOwner(button)
    if not owner and not NS.ControlSkin.ApplyButton(button, group.owner, MAIL_BUTTON_SPEC) then return end
    local foreign = owner and owner ~= group.owner and owner ~= parentOwner and owner ~= "uipanel-buttons"
    for _, key in ipairs(mailButtonSlices) do
        local slice = Field(button, key)
        if Kit.ParentIs(slice, button) then
            if foreign then NS.Cosmetics.ReleaseDecoration(slice, group.owner)
            elseif NS.Cosmetics.GetOwner(slice) ~= group.owner then NS.Cosmetics.HideDecoration(slice, group.owner) end
        end
    end
end

local function SkinMailActions(group, parentOwner)
    for parentName, names in pairs(mailActions) do
        local parent = Field(_G, parentName)
        for _, name in ipairs(names) do
            SkinMailAction(group, parentOwner, parent, Field(_G, name))
        end
    end
end

-- OpenMailBodyText is SimpleHTML and uses the paragraph style for plain
-- mail. Adapt its element-specific color to the reversible color ledger.
local MailParagraph = {}
local mailParagraphMeta = { __index = MailParagraph }
function MailParagraph:IsForbidden() return Safety.IsForbidden(self.target) end
function MailParagraph:IsProtected() return Safety.GetProtection(self.target) end
function MailParagraph:GetTextColor() return Safety.Call(self.target, "GetTextColor", "P") end
function MailParagraph:SetTextColor(r, g, b, a) self.target:SetTextColor("P", r, g, b, a) end

local function SkinInvoiceLabel(region, colors)
    if Kit.ObjectType(region) == "FontString" then
        Kit.SetTextColor(colors, region, "text")
    end
end

local function SkinMailText(group)
    local colors = group.textColors
    if not colors then
        colors = Kit.NewTextColors()
        group.textColors = colors
    end
    local body = Field(_G, "OpenMailBodyText")
    if Safety.HasMethod(body, "SetTextColor") then
        if not group.paragraph or group.paragraph.target ~= body then
            group.paragraph = setmetatable({ target = body }, mailParagraphMeta)
        end
        Kit.SetTextColor(colors, group.paragraph, "text")
    end
    Kit.SetTextColor(colors, Field(_G, "SendMailBodyEditBox"), "text")

    -- MailFrame.xml places the invoice labels, count and arithmetic signs
    -- directly on these frames. The coin amounts live in child controls.
    Kit.ForEachRegion(Field(_G, "OpenMailInvoiceFrame"), SkinInvoiceLabel, colors)
    Kit.ForEachRegion(Field(_G, "OpenMailDepositMoneyFrame"), SkinInvoiceLabel, colors)
    Kit.ForEachRegion(Field(_G, "OpenMailHouseCutMoneyFrame"), SkinInvoiceLabel, colors)
    Kit.ForEachRegion(Field(_G, "OpenMailSalePriceMoneyFrame"), SkinInvoiceLabel, colors)
    local consortium = Field(_G, "ConsortiumMailFrame")
    local commission = Field(consortium, "CommissionPaidDisplay")
    Kit.ForEachRegion(consortium, SkinInvoiceLabel, colors)
    Kit.ForEachRegion(commission, SkinInvoiceLabel, colors)
    Kit.ForEachRegion(Field(commission, "MoneyDisplayFrame"), SkinInvoiceLabel, colors)
end

local mailHint = {}

local function CaptureMailBody(_, text)
    if mailHint.group then
        mailHint.empty = Safety.Public(text)
            and (text == nil or type(text) == "string" and not text:find("%S"))
    end
end

local function ShowMailHint(shown)
    if mailHint.shown ~= shown then
        mailHint.shown = shown
        mailHint.label:SetAlpha(shown and 1 or 0)
    end
end

local function RefreshMailHint()
    if not mailHint.group then return end
    -- The native update sets the body before switching its invoice panes.
    ShowMailHint(mailHint.empty == true
        and Safety.Read(Field(_G, "OpenMailInvoiceFrame"), "IsShown") == false
        and Safety.Read(Field(_G, "ConsortiumMailFrame"), "IsShown") == false)
end

local function SkinMailHint(group)
    if not mailHint.label then
        local child = Field(_G, "OpenMailScrollChildFrame")
        local body = Field(_G, "OpenMailBodyText")
        if not Safety.CanCreateRegions(child, true) or not Safety.HasMethod(child, "CreateFontString")
            or not Safety.HasMethod(body, "SetText") then return end
        local frame = Field(_G, "OpenMailFrame")
        if not Kit.HookFunction(frame, "Update", RefreshMailHint)
            and not Kit.HookGlobal("OpenMail_Update", RefreshMailHint) then return end
        Kit.HookFunction(body, "SetText", CaptureMailBody)
        mailHint.label = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        mailHint.label:SetPoint("CENTER")
        ShowMailHint(false)
    end
    mailHint.group = group
    mailHint.label:SetText(NS.L["No message text."])
    mailHint.label:SetTextColor(NS.Theme.GetColor("muted"))
end

local function RefreshMailColors()
    for _, group in pairs(Commerce.groups) do
        if group.active and group.textColors then Kit.RefreshTextColors(group.textColors) end
    end
    if mailHint.group and mailHint.label then mailHint.label:SetTextColor(NS.Theme.GetColor("muted")) end
end
local mailColors = { color = { text = true, muted = true } }

local function SkinMail(owner, parentOwner)
    if NS.IsCombatLocked() then return false, "combat" end
    local group = Group(owner)
    Fade(group, _G.InboxFrameBg)
    for index = 1, MAIL_ROW_COUNT do
        SkinMailRow(group, _G["MailItem" .. index])
    end

    for index = 1, #mailStationery do
        Fade(group, _G[mailStationery[index]])
    end
    FadeMatchingTexture(group, _G.SendMailFrame, _G.SendMailHorizontalBarLeft)
    FadeMatchingTexture(group, _G.OpenMailFrame, _G.OpenMailHorizontalBarLeft)

    -- InboxFrame is a 384x512 implementation container which extends far
    -- beyond the visible inbox. Generic window skinning may have attached a
    -- surface to it; keep that surface hidden and skin the seven visible rows
    -- instead, otherwise the mailbox grows a large empty dark rectangle.
    NS.Surface.SetVisible(InboxFrame, false)
    SkinPanel(group, _G.SendMailScrollFrame, MAIL_BODY_SPEC)
    SkinPanel(group, _G.OpenMailScrollFrame, MAIL_BODY_SPEC)
    SkinMailText(group)
    SkinMailHint(group)
    NS.Registry.WatchSettings(RefreshMailColors, mailColors)
    Kit.SkinControl(group, _G.SendMailNameEditBox, MAIL_INPUT_SPEC, "ApplySearchBox")
    Kit.SkinControl(group, _G.SendMailSubjectEditBox, MAIL_INPUT_SPEC, "ApplySearchBox")
    Kit.SkinControl(group, _G.MailFrameTab1, TAB_SPEC, "ApplyTab")
    Kit.SkinControl(group, _G.MailFrameTab2, TAB_SPEC, "ApplyTab")
    SkinMailActions(group, parentOwner)

    for index = 1, MAIL_ATTACHMENT_COUNT do
        SkinMailAttachment(group, "SendMailAttachment" .. index, true)
        SkinMailAttachment(group, "OpenMailAttachmentButton" .. index)
    end
    return true
end

-- Runs for every row Blizzard initializes while the lists scroll: a row that
-- already carries its current surface is not painted again (Kit.Ensure).
local function SkinAuctionRow(row, kind, owner)
    local group = Commerce.groups[owner]
    if not group or not group.active or NS.IsCombatLocked() or not row then
        return false
    end
    if kind == "category" then
        Fade(group, Field(row, "NormalTexture"))
        Fade(group, Field(row, "Lines"))
        -- SelectedTexture and HighlightTexture convey Blizzard selection.
        return Kit.Ensure(group, row, CATEGORY_ROW_SPEC)
    end
    if kind == "item" then
        Fade(group, Field(row, "NormalTexture"))
    end
    -- Summary rows have no neutral background art; the surface supplies one
    -- while item icons and selection/highlight overlays remain intact.
    return Kit.Ensure(group, row, ROW_SPEC)
end

-- Registered once per ScrollBox as callback(registration, row).
local function OnRowInitialized(registration, row)
    SkinAuctionRow(row, registration.kind, registration.owner)
end

local function RegisterScrollBox(scrollBox, kind, owner)
    if not scrollBox or Commerce.scrollBoxes[scrollBox] then
        return false
    end
    local registration = { owner = owner, kind = kind }
    registration.event = Kit.RegisterRowCallback(scrollBox, OnRowInitialized, registration)
    if not registration.event then return false end
    Commerce.scrollBoxes[scrollBox] = registration
    if not NS.IsCombatLocked() then
        Kit.ForEachRow(scrollBox, function(row) SkinAuctionRow(row, kind, owner) end)
    end
    return true
end

local function SkinAuction(owner)
    local frame = _G.AuctionHouseFrame
    if NS.IsCombatLocked() then return false, "combat" end
    if not frame then return false, "missing" end
    if not NS.Safety.CanDecorate(frame, true) then
        return false, "protected"
    end
    local group = Group(owner)
    for index = 1, #auctionPanelPaths do
        local spec = index == #auctionPanelPaths and POPUP_SPEC or CARD_SPEC
        SkinPanel(group, Kit.PathOf(frame, auctionPanelPaths[index]), spec)
    end

    local search = Field(frame, "SearchBar")
    Kit.SkinControl(group, Field(search, "SearchBox"), SEARCH_SPEC, "ApplySearchBox")
    Kit.SkinControl(group, Field(search, "SearchButton"), BUTTON_SPEC)
    Kit.SkinControl(group, Field(search, "FilterButton"), BUTTON_SPEC)
    Kit.SkinControl(group, Field(frame, "BuyTab"), TAB_SPEC, "ApplyTab")
    Kit.SkinControl(group, Field(frame, "SellTab"), TAB_SPEC, "ApplyTab")
    Kit.SkinControl(group, Field(frame, "AuctionsTab"), TAB_SPEC, "ApplyTab")
    local auctions = Field(frame, "AuctionsFrame")
    Kit.SkinControl(group, Field(auctions, "AuctionsTab"), TAB_SPEC, "ApplyTab")
    Kit.SkinControl(group, Field(auctions, "BidsTab"), TAB_SPEC, "ApplyTab")

    for index = 1, #auctionScrollPaths do
        local path = auctionScrollPaths[index]
        RegisterScrollBox(Kit.PathOf(frame, path), path.kind, owner)
    end
    return true
end

local function UnregisterOwner(owner)
    for scrollBox, registration in pairs(Commerce.scrollBoxes) do
        if registration.owner == owner then
            Kit.UnregisterRowCallback(scrollBox, registration.event, registration)
            Commerce.scrollBoxes[scrollBox] = nil
        end
    end
end

local function DisableGroup(owner)
    local group = Commerce.groups[owner]
    if not group then return true end
    group.active = false
    if mailHint.group == group then
        mailHint.group = nil
        mailHint.empty = nil
        ShowMailHint(false)
    end
    UnregisterOwner(owner)
    NS.ControlSkin.DisableOwner(owner)
    NS.Cosmetics.RestoreOwner(owner)
    if group.textColors then Kit.RestoreTextColors(group.textColors) end
    Kit.HideSurfaces(group)
    Commerce.groups[owner] = nil
    return true
end

local function AuctionKey(parentOwner)
    return "commerce:auction:" .. parentOwner
end

-- The Auction House UI can load during combat (another addon or a binding
-- loads it); its skin then follows once combat ends instead of being lost.
local function ScheduleAuction(parentOwner)
    local state = Commerce.owners[parentOwner]
    if not state or state.auctionWaiting then return end
    state.auctionWaiting = true
    EventUtil.ContinueOnAddOnLoaded(AUCTION_ADDON, function()
        local current = Commerce.owners[parentOwner]
        if not current then return end
        current.auctionWaiting = nil
        NS.CombatGate.RunOrDefer(AuctionKey(parentOwner), function()
            local owner = Commerce.owners[parentOwner]
            if owner and owner.active and NS.DB.skinCategories.economy ~= false then
                SkinAuction(owner.auctionOwner)
            end
        end)
    end)
end

function Commerce.Apply(parentOwner)
    parentOwner = parentOwner or DEFAULT_OWNER
    local state = Commerce.owners[parentOwner]
    if not state then
        state = {
            mailOwner = parentOwner .. ":commerce:mail",
            auctionOwner = parentOwner .. ":commerce:auction",
        }
        Commerce.owners[parentOwner] = state
    end
    state.active = true
    local applied = false
    if NS.DB.skinCategories.social ~= false then
        applied = SkinMail(state.mailOwner, parentOwner) == true or applied
    else
        DisableGroup(state.mailOwner)
    end
    if NS.DB.skinCategories.economy ~= false then
        if _G.AuctionHouseFrame then
            applied = SkinAuction(state.auctionOwner) == true or applied
        else
            ScheduleAuction(parentOwner)
        end
    else
        DisableGroup(state.auctionOwner)
    end
    return applied or state.auctionWaiting == true, applied and "applied" or "waiting"
end

function Commerce.Disable(parentOwner)
    parentOwner = parentOwner or DEFAULT_OWNER
    local state = Commerce.owners[parentOwner]
    if not state then return true end
    state.active = false
    NS.CombatGate.Cancel(AuctionKey(parentOwner))
    DisableGroup(state.mailOwner)
    DisableGroup(state.auctionOwner)
    Commerce.owners[parentOwner] = nil
    return true
end

function Commerce.GetStatus(parentOwner)
    local state = Commerce.owners[parentOwner or DEFAULT_OWNER]
    return {
        active = state and state.active == true or false,
        mail = state and Commerce.groups[state.mailOwner] ~= nil or false,
        auction = state and Commerce.groups[state.auctionOwner] ~= nil or false,
        auctionWaiting = state and state.auctionWaiting == true or false,
    }
end

return Commerce
