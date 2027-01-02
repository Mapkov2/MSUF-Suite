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

local function StyleLabel(label, size, color)
    local c = M.textConfig
    S.SetStyledFont(label, M.textPath, size, NS.HUDTextArgs(c))
    if color == WHITE then label:SetTextColor(NS.AFKTextRGB(c.textColor, WHITE))
    elseif color == MUTED then label:SetTextColor(NS.AFKTextRGB(c.mutedColor, MUTED)) end
end

local function Label(parent, size, color, text, shared, quality)
    local label = S.CreateFontString(parent, nil, "OVERLAY")
    StyleLabel(label, size, color)
    if not shared then fontLabels[#fontLabels + 1] = { label, size, not quality and color } end
    if color == GOLD then label:SetTextColor(color[1], color[2], color[3]) end
    label:SetText(text)
    label:SetJustifyH("LEFT")
    return label
end

local function Rule(parent, x, y, width, alpha)
    local line = Fill(parent, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], alpha)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    line:SetSize(width, 1)
    return line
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
    local icon = S.PrepareIconTexture(S.CreateTexture(slot, nil, "OVERLAY"), true)
    icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 4, -4)
    icon:SetSize(49, 49)
    icon:SetTexture(nil)
    local name = Label(slot, 17, WHITE, "", false, true)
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
    self.stage, self.fallback, self.fallbackNote = stage, fallback, fallbackNote
end

local function CreateEquipment(self)
    local stage = S.CreateFrame("Frame", nil, self.classic)
    stage:SetAllPoints(self.classic)
    self.equipment = stage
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
    self.icons, self.itemNames, self.captions = icons, itemNames, captions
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
    self.leftRule = Rule(panel, 68, -203, 414, .72)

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
    self.rightRule = Rule(panel, 1540, -314, 418, .72)

    local hint = Label(panel, 18, MUTED, Tr("MOVE OR USE /AFK TO RETURN"))
    hint:SetPoint("BOTTOM", panel, "BOTTOM", 0, 30)
    self.name, self.class, self.zone = name, class, zone
    self.brand, self.subtitle, self.zoneLabel = brand, subtitle, zoneLabel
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
    self.shade = shade

    local panel = S.CreateFrame("Frame", nil, host)
    panel:SetPoint("CENTER", host, "CENTER", 0, 0)
    panel:SetSize(2040, 1120)
    panel:EnableMouse(false)
    local close = S.CreateFrame("Button", nil, panel)
    close:SetSize(168, 36)
    close:SetFrameLevel(1100)
    self.closeFill = Fill(close, "BACKGROUND", .09, .09, .10, .96)
    self.closeFill:SetAllPoints()
    local caption = Label(close, 16, GOLD, S.BlizzardText("CLOSE", "Close"), true)
    self.closeCaption = caption
    caption:SetPoint("CENTER")
    close:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    close:SetScript("OnClick", Dismiss)
    self.host, self.panel, self.closeButton = host, panel, close
    host:Hide()
end

local function CreateClassic(self)
    local classic = S.CreateFrame("Frame", nil, self.panel)
    classic:SetAllPoints(self.panel)
    classic:EnableMouse(false)
    self.backdrops = CreateBackdrops(classic)
    CreateTexts(self, classic)
    self.classic = classic
end

-- FontBridge advances its revision for font changes and cold-font recovery.
-- Hidden layouts pick up only the latest revision immediately before display.
local function RefreshFonts(self, config)
    self.textConfig = config
    if not NS.AFKTextChanged(self, config) then return end
    self.textPath = S.ResolveFont(config.font) or S.GlobalFontPath()
    if self.closeCaption then StyleLabel(self.closeCaption, 16) end
    for i = 1, #fontLabels do
        local entry = fontLabels[i]
        StyleLabel(entry[1], entry[2], entry[3])
    end
    if self.viewVisible then NS.AFKView.RefreshText(self.view, config) end
end

-- The portrait stays visible until the 3D actor has loaded.
local function RefreshPortrait(self)
    self.fallback:SetTexture(EMPTY_ICON)
    self.fallback:SetTexCoord(0, 1, 0, 1)
    SetPortraitTexture(self.fallback, "player")
end

local function CheckModel(self, actor)
    if actor ~= self.modelActor or not self.host:IsShown() then return end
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
    self.onModelLoaded = self.onModelLoaded or function(loadedActor) CheckModel(self, loadedActor) end
    actor:SetOnModelLoadedCallback(self.onModelLoaded)
    actor:UseUnitSheatheCategory(true)
    actor:SetModelByUnit("player", true, true, false, true)
    CheckModel(self, actor)
end

-- All layouts follow the character sheet. Retail 12.1.0 and 12.1.5 lack the query.
function P.AFKUsesAmmo()
    local ammo = UnitUsesAmmo and UnitUsesAmmo("player")
    return Public(ammo) and ammo == true
end

local function RefreshEquipment(self)
    if self.ammoSlot then self.ammoSlot:SetShown(P.AFKUsesAmmo()) end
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
    if self.cameraSpinning or type(MoveViewLeftStart) ~= "function" or type(MoveViewLeftStop) ~= "function" then return end
    MoveViewLeftStart(.035)
    self.cameraSpinning = MoveViewLeftStop
end

local function StopCamera(self)
    local stop = self.cameraSpinning
    if not stop then return end
    self.cameraSpinning = nil
    stop()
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

local function ReleaseLayout(self)
    if self.view and self.viewVisible then
        self.viewVisible = nil
        NS.AFKView.Hide(self.view)
    end
    if not self.modern and self.classic then
        self.classic:Hide()
        if not self.stage or not self.stage:IsShown() then return end
        self.model:Hide()
        local actor = self.modelActor
        if actor then
            self.modelActor = nil
            actor:SetOnModelLoadedCallback(nil)
        end
        self.model:ReleaseAllActors()
    end
end

local function Hide(self)
    if self.watchingMovement then
        self.context:RemoveEvent("PLAYER_STARTED_MOVING")
        self.context:RemoveEvent("LFG_PROPOSAL_SHOW")
        self.context:RemoveEvent("READY_CHECK")
        self.watchingMovement = nil
    end
    if self.recheckJob and self.recheckJob.pending then self.recheckJob:Cancel() end
    StopCamera(self)
    local shown = self.host and self.host:IsShown()
    if self.testing then
        self.testFrame:UnregisterAllEvents()
        self.testFrame:Hide()
    elseif shown then
        self.context:RemoveEvent("ZONE_CHANGED_NEW_AREA")
        self.context:RemoveEvent("GLOBAL_MOUSE_DOWN")
        self.context:RemoveEvent("GLOBAL_MOUSE_UP")
        self.context:Cancel(Attention)
        self.coverDown = nil
    end
    if shown then
        self.host:Hide()
        NS.Dispatch(ReleaseLayout, self)
    end
    RestoreMinimap(self)
    RestoreUI(self)
    local closed = self.onClosed
    self.testing, self.onClosed = nil, nil
    if closed then NS.Dispatch(closed) end
end

local CombatActive = NS.InCombat
local OnEvent, Recheck

local function StartStatusEvents(self)
    self.recheckJob = self.recheckJob or self.context:Coalesce(.1, Recheck)
    self.context:Event("PLAYER_ENTERING_WORLD", OnEvent, IN_COMBAT)
    self.context:Event("PLAYER_LEAVING_WORLD", Hide, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_DISABLED", OnEvent, IN_COMBAT)
    self.context:Event("PLAYER_FLAGS_CHANGED", OnEvent, IN_COMBAT)
    self.context:Event("UNIT_FLAGS", OnEvent, IN_COMBAT, "player")
end

-- Only a visible cover or a pending secret read needs dismissal events.
local function WatchMovement(self)
    if self.watchingMovement then return end
    self.context:Event("PLAYER_STARTED_MOVING", Hide, IN_COMBAT)
    self.context:Event("LFG_PROPOSAL_SHOW", Attention, IN_COMBAT)
    self.context:Event("READY_CHECK", Attention, IN_COMBAT)
    self.watchingMovement = true
end

local function EnterCombat(self)
    if self.inCombat then return end
    self.inCombat = true
    self.context:Event("PLAYER_REGEN_ENABLED", OnEvent, IN_COMBAT)
    self.context:RemoveEvent("PLAYER_ENTERING_WORLD")
    self.context:RemoveEvent("PLAYER_LEAVING_WORLD")
    self.context:RemoveEvent("PLAYER_REGEN_DISABLED")
    self.context:RemoveEvent("PLAYER_FLAGS_CHANGED")
    self.context:RemoveEvent("UNIT_FLAGS")
    Hide(self)
end

-- STYLE > Shapes (HUD): the backdrops as panels and Close as a control, painted on a show after a shape change.
local shaped = {}
local function PaintShapes(self)
    local Shape, Skin = NS.Shape, NS.Skin
    if self.shapeRevision == Shape.Revision() and self.shapedModern == self.modern then return end
    self.shapedModern = self.modern
    self.shapeRevision = Shape.Revision()
    local family, lean = Shape.Family("hud"), Shape.Lean("hud")
    local panel = family ~= "square" and Skin.GetWindowShape(family, Shape.Size("hud"), lean)
    local button = family ~= "square" and Skin.GetOwnedControlGeometry(36, family, lean) or false
    if not self.modern then
        for _, backdrop in ipairs(self.backdrops) do
            shaped[backdrop] = Skin.PaintPanelFill(backdrop, panel or false, shaped[backdrop], .004, .008, .014, .92)
        end
    end
    shaped[self.closeFill] = Skin.PaintPanelFill(self.closeFill, button, shaped[self.closeFill], .09, .09, .10, .96)
end

-- The panel fits the screen at the UIParent visual scale, although the host
-- lives under WorldFrame.
local function PanelScale(self)
    local scale = math.min(1, UIParent:GetWidth() / 2120, UIParent:GetHeight() / 1180)
    return scale * UIParent:GetEffectiveScale() / self.host:GetEffectiveScale()
end

local function PaintClassicStage(self, config, mask, inset)
    if NS.AFKFieldOn(mask, 5) then
        if not self.equipment then CreateEquipment(self) end
        self.equipment:Show()
        RefreshEquipment(self)
    elseif self.equipment then self.equipment:Hide() end
    if not NS.AFKFieldOn(mask, 1) then
        if self.stage then self.stage:Hide() end
        return
    end
    if not self.stage then CreateStage(self, self.classic) end
    self.stage:Show()
    local factor = (config.classicScale or 100) / 100
    self.model:ClearAllPoints()
    self.model:SetPoint("CENTER", self.stage, "CENTER", 5, 16 - inset / 2)
    self.model:SetSize(900 * factor, (1020 - inset) * factor)
    RefreshPortrait(self)
    self.model:Show()
    RefreshModel(self)
end

local function PaintClassic(self, config)
    local mask = config.classicFields or NS.AFKLayouts[1].mask
    local on = NS.AFKFieldOn
    self.classic:Show()
    local r, g, b = NS.RGB(config.classicAccent or NS.AFKLayouts[1][4])
    self.brand:SetTextColor(r, g, b)
    self.class:SetTextColor(r, g, b)
    self.subtitle:SetTextColor(r, g, b)
    self.leftRule:SetColorTexture(r, g, b, .72)
    self.rightRule:SetColorTexture(r, g, b, .72)
    self.name:SetShown(on(mask, 2))
    if on(mask, 2) then self.name:SetText(PlayerDisplayName()) end
    self.class:SetShown(on(mask, 3))
    if on(mask, 3) then
        local class = PublicText((UnitClass("player"))) or ""
        local level = UnitLevel("player")
        if Number(level) and level > 0 then
            class = Tr("LEVEL %d"):format(level) .. (class ~= "" and "  /  " .. class or "")
        end
        self.class:SetText(class)
    end
    self.zoneLabel:SetShown(on(mask, 6))
    self.zone:SetShown(on(mask, 6))
    if on(mask, 6) then self.zone:SetText(PublicText(GetZoneText()) or "") end
    local inset = NS.AFKClassicInset(mask)
    PaintClassicStage(self, config, mask, inset)
    if inset > 0 then
        self.view = self.view or NS.AFKView.Create(self.panel)
        self.viewVisible = true
        NS.AFKView.Paint(self.view, config, nil, false)
    end
end

local function UpdateZone(self)
    if NS.InCombat() or not self.host:IsShown() then return end
    local zone = PublicText(GetZoneText()) or ""
    if self.modern then NS.AFKView.RefreshZone(self.view, zone) else self.zone:SetText(zone) end
end

local function Show(self)
    local config = S.Config(ID)
    RefreshFonts(self, config)
    Create(self)
    local layout = config.layout or 1
    self.modern = layout > 1
    if self.modern then
        self.view = self.view or NS.AFKView.Create(self.panel)
    elseif not self.classic then
        CreateClassic(self)
    end
    self.closeButton:ClearAllPoints()
    if self.modern then
        self.closeButton:SetPoint("TOP", self.panel, "TOP", 0, -16)
    else
        self.closeButton:SetPoint("BOTTOM", self.panel, "BOTTOM", 0, 64)
    end
    local dim = self.modern and NS.AFKView.Dim(config) or (config.classicDim or NS.AFKLayouts[1][3]) / 100
    self.shade:SetColorTexture(.009, .014, .023, dim)
    PaintShapes(self)
    self.panel:SetScale(PanelScale(self))
    self.host:Show()
    if not self.testing then
        WatchMovement(self)
        self.context:Event("GLOBAL_MOUSE_DOWN", CoverMouse, IN_COMBAT)
        self.context:Event("GLOBAL_MOUSE_UP", CoverMouse, IN_COMBAT)
    end
    -- Test the same scene and orbit without changing the player's AFK flag.
    FadeUI(self)
    HideMinimap(self)
    if self.modern then
        self.viewVisible = true
        local def = NS.AFKLayouts[layout]
        local name = NS.AFKFieldOn(config[def[1] .. "Fields"] or def.mask, 2) and PlayerDisplayName()
        NS.AFKView.Paint(self.view, config, name, false)
    else
        PaintClassic(self, config)
    end
    if not self.testing and (self.modern and self.view.zoneIndex or not self.modern and self.zone:IsShown()) then
        self.context:Event("ZONE_CHANGED_NEW_AREA", UpdateZone, IN_COMBAT)
    end
    if config[NS.AFKLayouts[layout][1] .. "Camera"] ~= false then StartCamera(self) end
    return true
end

local Update

-- One grace check after a secret AFK read. Hiding or combat cancels it.
Recheck = function(self)
    if not self.inCombat then Update(self, true) end
end

local function ScheduleRecheck(self)
    WatchMovement(self)
    self.recheckJob:Request()
end

Update = function(self, deferred)
    if self.inCombat then return end
    if CombatActive() then
        EnterCombat(self)
        return
    end
    if self.testing then return end
    local value = UnitIsAFK("player")
    -- Chat lockdown after /afk can make the result secret. Retry once after
    -- the command; if it remains unreadable, close the overlay so it cannot
    -- strand the player behind a faded UI.
    if not Public(value) or type(value) ~= "boolean" then
        if deferred then Hide(self) else ScheduleRecheck(self) end
        return
    end
    if value then
        if self.dismissed then
            if deferred then Hide(self) end
            return
        end
        -- Fading UIParent hides the open editor but leaves its keyboard and
        -- mouse handlers active. Skip this absence even if the menu closes.
        local menu = NS.HostBridge.LoadedMenu()
        if menu and menu.frame and menu.frame:IsVisible() then
            self.dismissed = true
            Hide(self)
            return
        end
        if not self.host or not self.host:IsShown() then Show(self) end
    else
        self.dismissed = nil
        -- A secret minimap state can leave a restore outstanding after Hide.
        if self.watchingMovement or self.minimapWasShown or self.cameraSpinning or self.uiAlpha ~= nil then Hide(self) end
    end
end

-- A dungeon queue popup or a ready check needs the player's UI, which the
-- AFK screen fades out: the screen closes for the rest of this AFK period.
Attention = function(self)
    if self.testing then return Hide(self) end
    if not self.watchingMovement then return end
    self.dismissed = true
    Hide(self)
end

OnEvent = function(self, event, unit)
    if event == "PLAYER_REGEN_DISABLED" then
        EnterCombat(self)
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        self.inCombat = false
        self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
        StartStatusEvents(self)
    elseif self.inCombat then
        return
    elseif event ~= "PLAYER_ENTERING_WORLD" and Public(unit) and unit ~= nil and unit ~= "player" then
        return
    end
    Update(self)
end

function M:Enable()
    self.inCombat, self.dismissed = false, nil
    if CombatActive() then return EnterCombat(self) end
    StartStatusEvents(self)
    Update(self)
end

function M:Refresh()
    -- Enable, world and player flag events own AFK detection. A settings
    -- refresh only has work if a cover or pending status read is still ours.
    if self.inCombat or not (self.watchingMovement or self.testing or self.minimapWasShown) then return end
    Update(self)
    if not self.inCombat and self.host and self.host:IsShown() then
        RefreshFonts(self, S.Config(ID))
    end
end

function M:Disable()
    self.dismissed = nil
    Hide(self)
end

-- The settings test also works for a disabled module, without enabling it or
-- borrowing its context. This child listens only during the fullscreen test.
local function CreateTestFrame(self)
    local frame = S.CreateFrame("Frame", nil, self.host)
    frame:Hide()
    frame:SetAllPoints(self.host)
    frame:EnableMouse(false)
    frame:EnableKeyboard(true)
    frame:SetScript("OnKeyDown", function(owner, key)
        if not self.testing or CombatActive() then return end
        local escape = Public(key) and key == "ESCAPE"
        owner:SetPropagateKeyboardInput(not escape)
        if escape then Hide(self) end
    end)
    frame:SetScript("OnEvent", function(_, event)
        if not self.testing then return end
        if event == "PLAYER_REGEN_DISABLED" and self.active then
            EnterCombat(self)
        else
            Hide(self)
        end
    end)
    return frame
end

function NS.TestAFKScreen(onClosed)
    if M.testing or M.watchingMovement or CombatActive() or (M.active and M.inCombat) then return false end
    RefreshFonts(M, S.Config(ID))
    Create(M)
    M.testFrame = M.testFrame or CreateTestFrame(M)
    local frame = M.testFrame
    frame:SetPropagateKeyboardInput(true)
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_LEAVING_WORLD")
    frame:RegisterEvent("PLAYER_STARTED_MOVING")
    if NS.Client.SupportsEvent("LFG_PROPOSAL_SHOW") then frame:RegisterEvent("LFG_PROPOSAL_SHOW") end
    frame:RegisterEvent("READY_CHECK")
    M.testing = true
    frame:Show()
    if not NS.Dispatch(Show, M) then
        Hide(M)
        return false
    end
    M.onClosed = onClosed
    return true
end

S.Install(ID, M)
