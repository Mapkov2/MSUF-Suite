local _, P = ...
local NS, S = P.NS, P.Suite
local ID = "afkScreen"
local IN_COMBAT = { inCombat = true }

-- A cinematic screen while the player is AFK: the character model between
-- the equipped items, the regular UI faded out and a slow camera orbit.
-- It never opens or does work in combat.
local M = {}
local fontLabels = {}
local GOLD = { .88, .69, .42 }
local WHITE = { .96, .95, .91 }
local MUTED = { .67, .72, .76 }
local EMPTY_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- The slot list and its length are shared with the menu preview (catalog
-- HUD.lua): only WoW Forever's character sheet has the ranged and ammunition
-- slots at its end.
local SLOTS, AMMO_ROW = NS.AFKSlots, NS.AFK_AMMO_ROW
-- Blizzard's localized slot names (GlobalStrings), English through the
-- Suite locale only where a client lacks one.
local SLOT_NAMES = {
    { "HEADSLOT", "Head" }, { "NECKSLOT", "Neck" }, { "SHOULDERSLOT", "Shoulders" }, { "BACKSLOT", "Back" },
    { "CHESTSLOT", "Chest" }, { "SHIRTSLOT", "Shirt" }, { "TABARDSLOT", "Tabard" }, { "WRISTSLOT", "Wrists" },
    { "HANDSSLOT", "Hands" }, { "WAISTSLOT", "Waist" }, { "LEGSSLOT", "Legs" }, { "FEETSLOT", "Feet" },
    { "FINGER0SLOT", "Ring" }, { "FINGER1SLOT", "Ring" }, { "TRINKET0SLOT", "Trinket" }, { "TRINKET1SLOT", "Trinket" },
    { "MAINHANDSLOT", "Main Hand" }, { "SECONDARYHANDSLOT", "Off Hand" }, { "RANGEDSLOT", "Ranged" },
    { "AMMOSLOT", "Ammo" },
}
local Tr = S.Text

local Public, Number, PublicText = S.Public, S.Number, S.PublicText

local function PlayerDisplayName()
    local first, surname = UnitName("player")
    first = PublicText(first)
    if not first then return Tr("ADVENTURER") end
    if not NS.Client.isForever then return first end
    surname = PublicText(surname)
    if not surname then return first end
    local separator = PublicText(Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
    local suffix = separator .. surname
    if first:sub(-#suffix) == suffix then return first end
    return first .. suffix
end

local function Fill(parent, layer, r, g, b, a)
    local texture = S.CreateTexture(parent, nil, layer)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function Label(parent, size, color, text)
    local label = S.CreateFontString(parent, nil, "OVERLAY")
    S.SetFont(label, nil, size, "OUTLINE")
    fontLabels[#fontLabels + 1] = { label, size }
    label:SetTextColor(color[1], color[2], color[3])
    label:SetText(text)
    label:SetJustifyH("LEFT")
    return label
end

local function Rule(parent, x, y, width, alpha)
    local line = Fill(parent, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], alpha)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    line:SetSize(width, 1)
end

local function CreateSlot(parent, index, left)
    local slot = S.CreateFrame("Frame", nil, parent)
    slot:SetPoint("TOPLEFT", parent, "TOPLEFT", left and 68 or 1540, (left and -224 or -336) - (index - 1) * 77)
    slot:SetSize(418, 62)
    local border = Fill(slot, "BACKGROUND", .64, .51, .34, .75)
    border:SetSize(57, 57)
    border:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, 0)
    local inset = Fill(slot, "ARTWORK", .025, .029, .038, 1)
    inset:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
    inset:SetSize(53, 53)
    local icon = S.CreateTexture(slot, nil, "OVERLAY")
    icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 4, -4)
    icon:SetSize(49, 49)
    icon:SetTexture(nil)
    icon:SetTexCoord(.07, .93, .07, .93)
    local name = Label(slot, 17, WHITE, "")
    name:SetPoint("TOPLEFT", slot, "TOPLEFT", 72, -8)
    name:SetWidth(330)
    name:SetWordWrap(false)
    local caption = Label(slot, 12, MUTED, "")
    caption:SetPoint("TOPLEFT", slot, "TOPLEFT", 73, -35)
    return icon, name, caption, slot
end

-- Blizzard's character sheet setup (ModelSceneUtil) and this template load
-- with Blizzard's SharedXML on Retail and Forever.
local function CreateModel(stage)
    local model = S.CreateFrame("ModelScene", nil, stage, "NonInteractableModelSceneMixinTemplate")
    model:SetPoint("TOPLEFT", stage, "TOPLEFT", 575, -34)
    model:SetSize(900, 1020)
    model:EnableMouse(false)
    return model
end

-- Equipment and text need a quiet surface even when the camera faces a busy town.
local function CreateBackdrops(panel)
    local leftBackdrop = Fill(panel, "BACKGROUND", .004, .008, .014, .92)
    leftBackdrop:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    leftBackdrop:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    leftBackdrop:SetWidth(530)
    local rightBackdrop = Fill(panel, "BACKGROUND", .004, .008, .014, .92)
    rightBackdrop:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    rightBackdrop:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    rightBackdrop:SetWidth(540)
    return { leftBackdrop, rightBackdrop }
end

-- The character model, its fallback portrait and the equipment slots.
local function CreateStage(self, panel)
    local stage = S.CreateFrame("Frame", nil, panel)
    stage:SetAllPoints(panel)
    stage:EnableMouse(false)
    self.model = CreateModel(stage)
    local fallback = S.CreateTexture(stage, nil, "ARTWORK")
    fallback:SetPoint("CENTER", stage, "CENTER", 0, -10)
    fallback:SetSize(160, 160)
    fallback:SetTexture(EMPTY_ICON)
    local fallbackNote = Label(stage, 19, MUTED, Tr("CHARACTER PREVIEW"))
    fallbackNote:SetPoint("CENTER", stage, "CENTER", 0, -115)
    local icons, itemNames, captions = {}, {}, {}
    -- RefreshEquipment shows the ammunition slot only while the ranged weapon
    -- uses ammunition (UnitUsesAmmo, which Forever alone has).
    self.slotCount = NS.AFKSlotCount()
    for n = 1, self.slotCount do
        -- The ammunition has the tenth row of the left column: the right one
        -- (waist to ranged) already ends near the bottom of the panel.
        local ammo = n == AMMO_ROW
        local left = n <= 9 or ammo
        local slot
        icons[n], itemNames[n], captions[n], slot = CreateSlot(stage, ammo and 10 or (n <= 9 and n or n - 9), left)
        if ammo then self.ammoSlot = slot end
    end
    self.fallback, self.fallbackNote, self.icons = fallback, fallbackNote, icons
    self.itemNames, self.captions = itemNames, captions
end

-- The player's name and class on the left, the AFK title and the location
-- on the right.
local function CreateTexts(self, panel)
    local brand = Label(panel, 16, GOLD, "MSUF  /  SUITE")
    brand:SetPoint("TOPLEFT", panel, "TOPLEFT", 68, -52)
    local name = Label(panel, 48, WHITE, "")
    name:SetPoint("TOPLEFT", panel, "TOPLEFT", 62, -86)
    name:SetWidth(425)
    name:SetWordWrap(false)
    local class = Label(panel, 20, GOLD, "")
    class:SetPoint("TOPLEFT", panel, "TOPLEFT", 68, -152)
    class:SetWidth(415)
    class:SetWordWrap(false)
    Rule(panel, 68, -203, 414, .72)

    local afk = Label(panel, 92, WHITE, S.BlizzardText("AFK", "AFK"))
    afk:SetPoint("TOPLEFT", panel, "TOPLEFT", 1532, -48)
    local subtitle = Label(panel, 20, GOLD, Tr("AWAY FROM KEYBOARD"))
    subtitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 1540, -168)
    local zoneLabel = Label(panel, 13, MUTED, Tr("CURRENT LOCATION"))
    zoneLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 1540, -222)
    local zone = Label(panel, 23, WHITE, "")
    zone:SetPoint("TOPLEFT", panel, "TOPLEFT", 1538, -245)
    zone:SetWidth(424)
    zone:SetWordWrap(false)
    Rule(panel, 1540, -314, 418, .72)

    local hint = Label(panel, 18, MUTED, Tr("MOVE OR USE /AFK TO RETURN"))
    hint:SetPoint("BOTTOM", panel, "BOTTOM", 0, 30)
    self.name, self.class, self.zone = name, class, zone
end

local Attention
local function Create(self)
    if self.host then return end
    -- Keep the AFK scene outside UIParent so the regular UI can fade away.
    local host = S.CreateFrame("Frame", "MSUFSuiteAFKScreen", WorldFrame)
    host:SetAllPoints(UIParent)
    host:SetFrameStrata("TOOLTIP")
    host:SetFrameLevel(1000)
    -- The faded UI is still interactive. Consume the returning click here,
    -- before a control behind the cover can change a setting.
    local function Dismiss(_, button)
        if Public(button) and button == "LeftButton" then Attention(self) end
    end
    host:EnableMouse(true)
    host:SetScript("OnMouseUp", Dismiss)
    local shade = Fill(host, "BACKGROUND", .009, .014, .023, .68)
    shade:SetAllPoints(host)

    local panel = S.CreateFrame("Frame", nil, host)
    panel:SetPoint("CENTER", host, "CENTER", 0, 0)
    panel:SetSize(2040, 1120)
    panel:EnableMouse(false)
    self.backdrops = CreateBackdrops(panel)
    CreateStage(self, panel)
    CreateTexts(self, panel)
    local close = S.CreateFrame("Button", nil, panel)
    close:SetSize(168, 36)
    close:SetPoint("BOTTOM", panel, "BOTTOM", 0, 64)
    self.closeFill = Fill(close, "BACKGROUND", .09, .09, .10, .96)
    self.closeFill:SetAllPoints()
    local caption = Label(close, 16, GOLD, S.BlizzardText("CLOSE", "Close"))
    caption:SetPoint("CENTER")
    close:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    close:SetScript("OnClick", Dismiss)
    self.host, self.panel, self.closeButton = host, panel, close
    host:Hide()
end

-- The portrait stays visible until the 3D actor has loaded.
local function RefreshPortrait(self)
    self.fallback:SetTexture(EMPTY_ICON)
    self.fallback:SetTexCoord(0, 1, 0, 1)
    SetPortraitTexture(self.fallback, "player")
end

local function CheckModel(self, actor)
    if not self.host or not self.host:IsShown() or actor ~= self.modelActor then return end
    local fileID = actor:GetModelFileID()
    if Number(fileID) and fileID > 0 then
        self.fallback:Hide()
        self.fallbackNote:Hide()
    end
end

-- Blizzard's sheet setup may pick a separate animal-form actor for a druid in
-- flight or travel form; that actor is used when it is the only one.
-- ANIMAL_FORMS comes from Blizzard_FrameXMLBase/Constants.lua and the actor
-- methods from ModelSceneMixin and the ModelSceneActor API, which Retail and
-- Forever both have.
local function FormActor(model)
    local form = GetShapeshiftFormID()
    if not Number(form) then return nil end
    local formData = ANIMAL_FORMS[form]
    local tag = formData and formData.actorTag
    if type(tag) ~= "string" then return nil end
    return model:GetPlayerActor(tag)
end

local function SceneActor(model)
    local actor = model:GetPlayerActor()
    local formActor = FormActor(model)
    actor = actor or formActor
    if not actor then
        local iterator, state, initial = model:EnumerateActiveActors()
        actor = iterator(state, initial)
    end
    return actor, formActor
end

local function RefreshModel(self)
    self.fallback:Show()
    self.fallbackNote:Show()
    local model = self.model
    ModelSceneUtil.SetUpCharacterSheetScene(model)
    local actor, formActor = SceneActor(model)
    if not actor then return end
    -- Show the equipped character: dress the available actor from the
    -- player's native model and clear a separate animal-form actor.
    if formActor and formActor ~= actor then formActor:ClearModel() end
    self.modelActor = actor
    -- SetUpCharacterSheetScene releases actors, which clears their load callback.
    actor:SetOnModelLoadedCallback(function(loadedActor) CheckModel(self, loadedActor) end)
    actor:UseUnitSheatheCategory(true)
    actor:SetModelByUnit("player", true, true, false, true)
    CheckModel(self, actor)
end

local function RefreshEquipment(self)
    -- The character sheet shows the ammunition slot while the player's ranged
    -- weapon uses ammunition (PaperDollFrame_OnShow: UnitUsesAmmo, which
    -- Retail 12.1.0 and 12.1.5 lack).
    if self.ammoSlot then self.ammoSlot:SetShown(UnitUsesAmmo ~= nil and UnitUsesAmmo("player") == true) end
    for index = 1, self.slotCount do
        local slot = SLOTS[index]
        -- A texture ID (or nil for an empty slot) goes straight to the sink.
        self.icons[index]:SetTexture(GetInventoryItemTexture("player", slot))
        local itemName
        local red, green, blue = WHITE[1], WHITE[2], WHITE[3]
        local link = PublicText(GetInventoryItemLink("player", slot))
        if link then
            itemName = link:match("|h%[(.-)%]|h")
            -- 12.x links carry the named token |cnIQ<quality>: instead of
            -- |cffRRGGBB (ColorManager.lua), so the color follows the quality.
            local quality = GetInventoryItemQuality("player", slot)
            local color = Number(quality) and ITEM_QUALITY_COLORS[quality]
            if color then red, green, blue = color.r, color.g, color.b end
        end
        local slotName = S.BlizzardText(SLOT_NAMES[index][1], SLOT_NAMES[index][2])
        self.itemNames[index]:SetText(itemName or slotName)
        self.itemNames[index]:SetTextColor(red, green, blue)
        self.captions[index]:SetText(itemName and slotName or "")
    end
end

-- The camera functions are not referenced anywhere in Blizzard's UI source,
-- so their presence is checked instead of assumed.
local function StartCamera(self)
    if self.cameraSpinning or type(MoveViewLeftStart) ~= "function" then return end
    MoveViewLeftStart(.035)
    self.cameraSpinning = true
end

local function StopCamera(self)
    if not self.cameraSpinning or type(MoveViewLeftStop) ~= "function" then return end
    MoveViewLeftStop()
    self.cameraSpinning = false
end

-- Chat tabs and skinned micro buttons normally ignore inherited alpha. Their
-- owners may load before or during a fade and only touch their own artwork.
local function SetCover(visible)
    NS.afkCoverVisible = visible
    local listeners = NS.afkCoverListeners
    if not listeners then return end
    for _, notify in pairs(listeners) do NS.Dispatch(notify, visible) end
end

local function FadeUI(self)
    if self.uiAlpha ~= nil then return end
    local alpha = UIParent:GetAlpha()
    if not Public(alpha) then return end
    UIParent:SetAlpha(0)
    self.uiAlpha = alpha
    SetCover(true)
end

local function RestoreUI(self)
    if self.uiAlpha == nil then return end
    local current = UIParent:GetAlpha()
    -- Keep any newer alpha another addon set while the player was AFK.
    if not Public(current) or current == 0 then UIParent:SetAlpha(self.uiAlpha) end
    self.uiAlpha = nil
    SetCover(false)
end

local function HideMinimap(self)
    -- Native POI markers ignore alpha fading, so hide their drawing widget.
    if self.minimapWasShown then return end
    local shown = Minimap:IsShown()
    if Public(shown) and shown == true then
        Minimap:Hide()
        self.minimapWasShown = true
    end
end

local function RestoreMinimap(self)
    if not self.minimapWasShown then return end
    local shown = Minimap:IsShown()
    if not Public(shown) then return end
    if shown == false then Minimap:Show() end
    -- Shown again by someone else, or by us: either way it is not ours anymore.
    self.minimapWasShown = nil
end

-- A different frame can capture the release even while Close has pointer
-- focus. Keep the cover through that release so it cannot click the editor.
-- A normal OnClick or OnMouseUp dismisses immediately and cancels this job.
local function CoverMouse(self, event, button)
    if not Public(button) then self.coverDown = nil return end
    if button ~= "LeftButton" then return end
    local host, close = self.host:IsMouseMotionFocus(), self.closeButton:IsMouseMotionFocus()
    local over = (Public(host) and host == true) or (Public(close) and close == true)
    if event == "GLOBAL_MOUSE_DOWN" then
        self.coverDown = over
    else
        if over and self.coverDown then self.context:After(0, Attention) end
        self.coverDown = nil
    end
end

local function Hide(self)
    self.recheckJob:Cancel()
    StopCamera(self)
    if self.host and self.host:IsShown() then
        self.context:RemoveEvent("GLOBAL_MOUSE_DOWN")
        self.context:RemoveEvent("GLOBAL_MOUSE_UP")
        self.context:Cancel(Attention)
        self.coverDown = nil
        self.model:Hide()
        self.host:Hide()
    end
    RestoreMinimap(self)
    RestoreUI(self)
end

local CombatActive = NS.IsCombatLocked

local OnEvent

-- The status events fire often in groups; they are registered only outside
-- combat, and unit flags only for the player.
local function StartStatusEvents(self)
    self.context:Event("PLAYER_FLAGS_CHANGED", OnEvent, IN_COMBAT)
    self.context:Event("UNIT_FLAGS", OnEvent, IN_COMBAT, "player")
    self.context:Event("PLAYER_STARTED_MOVING", OnEvent, IN_COMBAT)
end

local function EnterCombat(self)
    if self.inCombat then return end
    self.inCombat = true
    self.context:RemoveEvent("PLAYER_FLAGS_CHANGED")
    self.context:RemoveEvent("UNIT_FLAGS")
    self.context:RemoveEvent("PLAYER_STARTED_MOVING")
    Hide(self)
end

-- STYLE > Shapes (HUD): the backdrops as panels and Close as a control, painted on a show after a shape change.
local shaped = {}
local function PaintShapes(self)
    local Shape, Skin = NS.Shape, NS.Skin
    if self.shapeRevision == Shape.Revision() then return end
    self.shapeRevision = Shape.Revision()
    local family, lean = Shape.Family("hud"), Shape.Lean("hud")
    local panel = family ~= "square" and Skin.GetWindowShape(family, Shape.Size("hud"), lean)
    local button = family ~= "square" and Skin.GetOwnedControlGeometry(36, family, lean) or false
    for _, backdrop in ipairs(self.backdrops) do
        shaped[backdrop] = Skin.PaintPanelFill(backdrop, panel or false, shaped[backdrop], .004, .008, .014, .92)
    end
    shaped[self.closeFill] = Skin.PaintPanelFill(self.closeFill, button, shaped[self.closeFill], .09, .09, .10, .96)
end

-- The panel fits the screen at the UIParent visual scale, although the host
-- lives under WorldFrame.
local function PanelScale(self)
    local scale = math.min(1, UIParent:GetWidth() / 2120, UIParent:GetHeight() / 1180)
    return scale * UIParent:GetEffectiveScale() / self.host:GetEffectiveScale()
end

local function Show(self)
    Create(self)
    PaintShapes(self)
    self.name:SetText(PlayerDisplayName())
    local class = PublicText((UnitClass("player"))) or ""
    local level = UnitLevel("player")
    if Number(level) and level > 0 then
        class = Tr("LEVEL %d"):format(level) .. (class ~= "" and "  /  " .. class or "")
    end
    self.class:SetText(class)
    self.zone:SetText(PublicText(GetZoneText()) or "")
    RefreshPortrait(self)
    RefreshEquipment(self)
    self.panel:SetScale(PanelScale(self))
    self.host:Show()
    self.context:Event("GLOBAL_MOUSE_DOWN", CoverMouse, IN_COMBAT)
    self.context:Event("GLOBAL_MOUSE_UP", CoverMouse, IN_COMBAT)
    self.model:Show()
    FadeUI(self)
    HideMinimap(self)
    RefreshModel(self)
    StartCamera(self)
end

local Update

-- The one grace check after a secret AFK read (self.recheckJob); hiding the
-- screen or combat cancels it.
local RECHECK_DELAY = .1
local function Recheck(self)
    if not self.inCombat then Update(self, true) end
end

local function ScheduleRecheck(self)
    self.recheckJob:Request()
end

Update = function(self, deferred)
    if self.inCombat then return end
    if CombatActive() then
        EnterCombat(self)
        return
    end
    local value = UnitIsAFK("player")
    -- Chat lockdown after /afk can make the result secret. Retry once after
    -- the command; if it remains unreadable, close the overlay so it cannot
    -- strand the player behind a faded UI.
    if not Public(value) or type(value) ~= "boolean" then
        if deferred then Hide(self) else ScheduleRecheck(self) end
        return
    end
    if value then
        if self.dismissed then return end
        -- Fading UIParent hides the open editor but leaves its keyboard and
        -- mouse handlers active. Skip this absence even if the menu closes.
        local menu = NS.HostBridge.LoadedMenu()
        if menu and menu.frame and menu.frame:IsVisible() then
            self.dismissed = true
            Hide(self)
            return
        end
        if not self.host or not self.host:IsShown() then Show(self) end
        StartCamera(self)
    else
        self.dismissed = nil
        Hide(self)
    end
end

-- A dungeon queue popup or a ready check needs the player's UI, which the
-- AFK screen fades out: the screen closes for the rest of this AFK period.
Attention = function(self)
    if not (self.host and self.host:IsShown()) and not self.recheckJob.pending then return end
    self.dismissed = true
    Hide(self)
end

OnEvent = function(self, event, unit)
    if event == "PLAYER_REGEN_DISABLED" then
        EnterCombat(self)
        return
    end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
        self.inCombat = false
        -- On /reload Enable can already have shown the screen. Only a
        -- dismissal releases that fade, even if a flag read is deferred.
        if not (self.host and self.host:IsShown()) then
            StopCamera(self)
            RestoreMinimap(self)
            RestoreUI(self)
        end
        if CombatActive() then
            EnterCombat(self)
            return
        end
        StartStatusEvents(self)
        Update(self)
        return
    end
    if event == "PLAYER_LEAVING_WORLD" then
        Hide(self)
        return
    end
    if event == "PLAYER_STARTED_MOVING" then
        if self.recheckJob.pending or (self.host and self.host:IsShown()) then Hide(self) end
        return
    end
    if self.inCombat then return end
    if event == "PLAYER_FLAGS_CHANGED" or event == "UNIT_FLAGS" then
        if not Public(unit) then
            Update(self)
            return
        end
        if unit ~= nil and unit ~= "player" then return end
    end
    Update(self)
end

function M:Enable()
    self.recheckJob = self.context:Coalesce(RECHECK_DELAY, Recheck)
    self.inCombat, self.dismissed = false, nil
    self.context:Event("LFG_PROPOSAL_SHOW", Attention, IN_COMBAT)
    self.context:Event("READY_CHECK", Attention, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", OnEvent, IN_COMBAT)
    self.context:Event("PLAYER_LEAVING_WORLD", OnEvent, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_DISABLED", OnEvent, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", OnEvent, IN_COMBAT)
    if CombatActive() then
        EnterCombat(self)
        return
    end
    StartStatusEvents(self)
    Update(self)
end

function M:Refresh()
    for i = 1, #fontLabels do
        local entry = fontLabels[i]
        S.SetFont(entry[1], nil, entry[2], "OUTLINE")
    end
    Update(self)
end

function M:Disable()
    self.dismissed = nil
    Hide(self)
end

S.Install(ID, M)
