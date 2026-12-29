-- Contract for merged Suite Character Panel presets, bag-to-slot equipping,
-- Basic granular detail toggles, and Retail/Forever Glass compositing.
local function Load(path, ...)
    local chunk, err = loadfile(path)
    assert(chunk, err)
    return chunk(...)
end

local function Wipe(t)
    for k in pairs(t) do t[k] = nil end
    return t
end

local function MakeRegion(kind, parent)
    local region = {
        kind = kind, parent = parent, shown = true, alpha = 1,
        points = {}, children = {}, regions = {}, scripts = {},
        strata = "MEDIUM", level = 10, width = 100, height = 40, scale = 1,
        ignoreAlpha = false, drawLayers = { OVERLAY = true },
    }
    function region:GetObjectType() return self.kind end
    function region:GetParent() return self.parent end
    function region:SetParent(p) self.parent = p end
    function region:IsForbidden() return false end
    function region:IsProtected() return false end
    function region:IsShown() return self.shown end
    function region:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function region:Show()
        self.shown = true
        if self.scripts.OnShow then for _, fn in ipairs(self.scripts.OnShow) do fn(self) end end
    end
    function region:Hide()
        self.shown = false
        if self.scripts.OnHide then for _, fn in ipairs(self.scripts.OnHide) do fn(self) end end
    end
    function region:SetShown(v) if v then self:Show() else self:Hide() end end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(a) self.alpha = a end
    function region:IsIgnoringParentAlpha() return self.ignoreAlpha end
    function region:SetIgnoreParentAlpha(v) self.ignoreAlpha = v == true end
    function region:GetFrameStrata() return self.strata end
    function region:SetFrameStrata(s) self.strata = s end
    function region:GetFrameLevel() return self.level end
    function region:SetFrameLevel(l) self.level = l end
    function region:HasFixedFrameLevel() return false end
    function region:GetEffectiveScale() return self.scale end
    function region:GetScale() return self.scale end
    function region:SetScale(s) self.scale = s end
    function region:GetWidth() return self.width end
    function region:GetHeight() return self.height end
    function region:GetSize() return self.width, self.height end
    function region:SetWidth(w) self.width, self.ownWidth = w, w end
    function region:SetHeight(h) self.height = h end
    function region:SetSize(w, h) self.width, self.height = w, h end
    function region:ClearAllPoints() Wipe(self.points) end
    function region:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function region:SetAllPoints() self.points = { { "TOPLEFT" }, { "BOTTOMRIGHT" } } end
    function region:GetNumPoints() return #self.points end
    function region:GetPoint(i) local p = self.points[i] if p then return unpack(p) end end
    function region:GetHitRectInsets() return 0, 0, 0, 0 end
    function region:SetHitRectInsets() end
    function region:EnableMouse(v) self.mouse = v == true end
    function region:EnableMouseWheel() end
    function region:RegisterForClicks() end
    function region:RegisterForDrag() end
    function region:SetClampedToScreen() end
    function region:SetMovable() end
    function region:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function region:SetVertexColor(r, g, b, a) self.vertex = { r, g, b, a or 1 } end
    function region:GetVertexColor() local c = self.vertex or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
    function region:SetTexture(t) self.texture = t end
    function region:SetTexCoord() end
    function region:SetText(t) self.text = t end
    function region:GetText() return self.text end
    function region:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a or 1 } end
    function region:SetJustifyH(side) self.justifyH = side end
    function region:SetWordWrap() end
    function region:SetFont() end
    function region:GetUnboundedStringWidth() return #(self.text or "") * 6 end
    function region:GetRegions() return unpack(self.regions) end
    function region:GetChildren() return unpack(self.children) end
    function region:IsDrawLayerEnabled(layer) return self.drawLayers[layer] ~= false end
    function region:SetDrawLayerEnabled(layer, on) self.drawLayers[layer] = on == true end
    function region:SetScript(name, fn) self.scripts[name] = fn and { fn } or nil end
    function region:HookScript(name, fn)
        self.scripts[name] = self.scripts[name] or {}
        self.scripts[name][#self.scripts[name] + 1] = fn
    end
    function region:CreateTexture(_, layer)
        local t = MakeRegion("Texture", self)
        t.layer = layer
        self.regions[#self.regions + 1] = t
        return t
    end
    function region:CreateFontString(_, layer)
        local fs = MakeRegion("FontString", self)
        fs.layer = layer
        self.regions[#self.regions + 1] = fs
        return fs
    end
    if parent and parent.children then parent.children[#parent.children + 1] = region end
    return region
end

local Secrets = dofile("tools/tests/suite_test_support.lua").StrictSecrets(".")
Secrets.GUARD_NAMES.falsy.Public = true

-- 1. GearSwap: bag candidates, unpack fallback, equip/unequip/cursor/drag, combat gating, context menu.
local function TestGearSwap()
    local combat, casting, cursorItem, cursorInfo = false, nil, false, nil
    local equippedAction, unequippedSlot, pickedInv, pickedBag, openedMenu
    _G.wipe = Wipe
    _G.EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION = 0xFFFFFFFD
    _G.ITEM_QUALITY_COLORS = { [4] = { hex = "|cffa335ee" } }
    local items = {
        [101] = true, -- ilvl 120 in bag 0 slot 2
        [102] = true, -- ilvl 135 in bag 1 slot 4
        [EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION] = true,
        [0xFFFFFFFE] = true, -- special location ignored
    }
    _G.GetInventoryItemsForSlot = function(slot, out)
        if slot == 1 then for k, v in pairs(items) do out[k] = v end end
    end
    _G.EquipmentManager_UnpackLocation = function() error("legacy decoder used despite the table decoder") end
    _G.EquipmentManager_GetLocationData = function(packed)
        assert(packed < EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION, "decoded a special location")
        if packed == 101 then return { isBags = true, bag = 0, slot = 2 } end
        if packed == 102 then return { isBags = true, bag = 1, slot = 4 } end
        return { isBags = false }
    end
    _G.C_Container = {
        GetContainerItemLink = function(bag, slot)
            if bag == 0 and slot == 2 then return "|cff0070dd|Hitem:101|h[Lower Helm]|h|r" end
            if bag == 1 and slot == 4 then return "|cffa335ee|Hitem:102|h[Higher Helm]|h|r" end
        end,
        GetContainerItemInfo = function(bag, slot) return { iconFileID = bag == 1 and 5002 or 5001 } end,
        PickupContainerItem = function(b, s) pickedBag = { b, s } end,
    }
    _G.C_Item = {
        GetItemInfo = function(link)
            if link:find("Higher") then return "Higher Helm", nil, 4, 135, nil, nil, nil, nil, nil, 5002 end
            return "Lower Helm", nil, 3, 120, nil, nil, nil, nil, nil, 5001
        end,
        GetDetailedItemLevelInfo = function(link) return link:find("Higher") and 135 or 120 end,
    }
    _G.UnitCastingInfo = function() return casting end
    _G.EquipmentManager_EquipItemByLocation = function(packed, slot) return { kind = "equip", packed = packed, slot = slot } end
    _G.EquipmentManager_UnequipItemInSlot = function(slot) return { kind = "unequip", slot = slot } end
    _G.EquipmentManager_RunAction = function(act)
        if act.kind == "equip" then equippedAction = act else unequippedSlot = act.slot end
    end
    _G.CursorHasItem = function() return cursorItem end
    _G.GetCursorInfo = function() return cursorInfo end
    _G.PickupInventoryItem = function(slot) pickedInv = slot end
    _G.PutItemInBackpack = function() error("unequip bypassed the equipment manager") end

    local ns = {
        Host = { InCombat = function() return combat end },
        Suite = {
            Dispatch = function(fn, ...) return fn(...) end,
            ContextMenu = function(_, build)
                local itemsOut = {}
                local root = {
                    CreateTitle = function(_, text) itemsOut.title = text end,
                    CreateButton = function(_, text, fn, arg) itemsOut[#itemsOut + 1] = { text = text, fn = fn, arg = arg } end,
                }
                build(nil, root)
                openedMenu = itemsOut
                return true
            end,
        },
        Text = function(s) return s end,
        Number = function(v) return type(v) == "number" and v or nil end,
        String = function(v) return type(v) == "string" and v or nil end,
        Public = function(value) return not Secrets.IsSecret(value) end,
    }
    Load("MSUF_Suite_CharacterPanel/GearSwap.lua", "MSUF_Suite_CharacterPanel", ns)
    local Swap = assert(ns.GearSwap)

    local list = Swap.Candidates(1)
    assert(#list == 2 and list[1].name == "Higher Helm" and list[1].level == 135
        and list[2].name == "Lower Helm" and list[2].level == 120,
        "bag swap candidates did not sort descending by item level")

    -- Candidates reuses its list. Keep the actual entry across decoder and combat checks.
    local item = list[1]
    -- Legacy hosts expose only the tuple decoder.
    local savedGetLoc = _G.EquipmentManager_GetLocationData
    _G.EquipmentManager_GetLocationData = nil
    _G.EquipmentManager_UnpackLocation = nil
    assert(#Swap.Candidates(1) == 0, "missing decoders yielded a bag location")
    _G.EquipmentManager_UnpackLocation = function(packed)
        assert(packed < EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION, "legacy decoder saw a special location")
        if packed == 102 then return false, false, true, false, 4, 1 end
        return false, false, false, false, 0, 0
    end
    local fallbackList = Swap.Candidates(1)
    assert(#fallbackList == 1 and fallbackList[1].bag == 1 and fallbackList[1].bagSlot == 4,
        "UnpackLocation fallback did not resolve bag candidates")
    _G.EquipmentManager_GetLocationData, _G.EquipmentManager_UnpackLocation = savedGetLoc, nil

    assert(Swap.EquipItem(item) and equippedAction and equippedAction.packed == 102 and equippedAction.slot == 1,
        "EquipItem did not run Blizzard's equipment manager action")
    assert(Swap.Unequip(1) and unequippedSlot == 1, "Unequip did not run Blizzard's unequip action")

    assert(Swap.EquipItem({ bag = item.bag, bagSlot = item.bagSlot, slot = 1, link = item.link })
        and pickedBag[1] == item.bag and pickedBag[2] == item.bagSlot and pickedInv == 1,
        "an unpacked bag entry did not use the cursor route")
    pickedBag, pickedInv = nil, nil

    -- Combat & casting refusal.
    combat, equippedAction, unequippedSlot = true, nil, nil
    assert(not Swap.EquipItem(item) and not Swap.Unequip(1) and #Swap.Candidates(1) == 0,
        "GearSwap did not refuse actions in combat")
    combat, casting = false, "Fireball"
    assert(not Swap.EquipItem(item) and not Swap.Unequip(1), "GearSwap did not refuse actions while casting")
    local stop = Secrets.Watch("MSUF_Suite_CharacterPanel/GearSwap.lua", {
        strict = true, secretCalls = { "UnitCastingInfo", "GetCursorInfo", "CursorHasItem" },
    })
    casting = Secrets.New("string")
    assert(not Swap.EquipItem(item) and not Swap.Unequip(1) and not equippedAction and not unequippedSlot,
        "an inaccessible cast allowed a gear action")
    casting = nil
    cursorInfo, cursorItem = Secrets.New("string"), Secrets.New("boolean")
    assert(not Swap.PickupSlot(1) and not Swap.EquipCursor(1) and not pickedInv, "unsafe cursor changed gear")
    local errors = stop()
    assert(#errors == 0, table.concat(errors, ", "))
    cursorInfo = "spell"
    assert(not Swap.PickupSlot(1) and not pickedInv, "pickup displaced a spell on the cursor")
    cursorInfo = nil

    -- Cursor drop & slot pickup.
    cursorItem = true
    assert(Swap.EquipCursor(1) and pickedInv == 1, "EquipCursor did not equip held bag item")
    cursorItem, pickedInv = false, nil
    assert(not Swap.EquipCursor(1) and pickedInv == nil, "EquipCursor acted with empty cursor")
    assert(Swap.PickupSlot(1) and pickedInv == 1, "PickupSlot did not pick up equipped slot")

    -- Detail rail group + context menu.
    local groups = {}
    Swap.AppendDetailGroup(groups, 1, true)
    assert(#groups == 1 and groups[1].title == "Equip from bags" and #groups[1].rows == 3
        and groups[1].rows[3].label == "Unequip to bags",
        "AppendDetailGroup did not add bag items and unequip row")
    local hovered
    local tip = { SetBagItem = function(_, bag, slot) hovered = bag * 100 + slot end }
    local detail = groups[1].rows[1]
    detail.tooltip(tip, detail.tooltipArgument)
    assert(hovered == 104, "gear tooltip did not use the current bag location")
    combat, hovered = true, nil
    detail.tooltip(tip, detail.tooltipArgument)
    assert(not hovered, "gear tooltip read a bag in combat")
    combat = false
    assert(Swap.OpenMenu({}, 1, true) and openedMenu and openedMenu.title == "Equip from bags" and #openedMenu == 3,
        "OpenMenu did not open quick-swap context menu")
    equippedAction = nil
    assert(openedMenu[1].text:find("|cffa335eeHigher Helm|r", 1, true), "missing item quality in equipment menu")
    -- Blizzard's menu closes only for an entry that returns nothing.
    local response = openedMenu[1].fn(openedMenu[1].arg)
    assert(equippedAction and equippedAction.packed == 102, "context menu entry did not equip item")
    assert(response == nil, "the menu stays open after a bag item was equipped")
    unequippedSlot = nil
    response = openedMenu[3].fn(openedMenu[3].arg)
    assert(unequippedSlot == 1 and response == nil, "the menu stays open after the item was unequipped")
    equippedAction = nil
    C_Container.GetContainerItemLink = function() return "|cff0070dd|Hitem:103|h[Another Helm]|h|r" end
    openedMenu[1].fn(openedMenu[1].arg)
    assert(not equippedAction, "an open menu equipped the item that moved into the bag slot")
end

-- 2. Retail Glass compositing, Retail model overlay suppression, Flyout z-order, and Shell-first skin order.
local function TestRetailGlassAndFlyout()
    _G.wipe = Wipe
    _G.C_Timer = { After = function(_, fn) fn() end }
    _G.hooksecurefunc = function(tbl, key, hook)
        local orig = tbl[key]
        tbl[key] = function(...)
            local r = orig and orig(...) or nil
            hook(...)
            return r
        end
    end
    local root = MakeRegion("Frame")
    root:SetSize(338, 424)
    local model = MakeRegion("ModelScene", root)
    local controls = MakeRegion("Frame", model)
    model.ControlFrame = controls
    local close = MakeRegion("Button", root)
    root.CloseButton = close
    local head = MakeRegion("Button", root)
    local weapon = MakeRegion("Button", root)
    local flyout = MakeRegion("Frame", root)
    flyout:SetFrameStrata("HIGH")
    flyout:SetFrameLevel(50)
    local retailTopLeft = MakeRegion("Texture", model)
    local retailOverlay = MakeRegion("Texture", model)
    retailOverlay:SetVertexColor(0, 0, 0, 0.7)

    _G.CharacterFrame = root
    _G.CharacterModelScene = model
    _G.CharacterHeadSlot = head
    _G.CharacterMainHandSlot = weapon
    _G.EquipmentFlyoutFrame = flyout
    _G.CharacterModelFrameBackgroundTopLeft = retailTopLeft
    _G.CharacterModelFrameBackgroundOverlay = retailOverlay

    local faded, suppressed, coverFn = {}, {}, nil
    local glassActive = true
    local suiteCore = { Skin = {} }
    local NS
    NS = {
        SuiteCore = function() return suiteCore end,
        Client = { isForever = false, IsGamepadUI = function() return false end },
        IsCombatLocked = function() return false end,
        CombatGate = { Cancel = function() end, RunOrDefer = function(_, fn) fn() end },
        Surface = { UsesGlassCompositing = function() return glassActive end },
        CharacterDetails = { views = {} },
        ContentMotion = {
            records = {}, active = {}, StopOwner = function() end,
            SetOpeningCover = function(_, fn) coverFn = fn end,
        },
        WindowControls = { SetSuitePresentation = function() end, SuiteAction = function() return true end },
        WindowFocus = { Present = function() end },
        Safety = {
            Public = function(v) return v ~= nil end,
            Field = function(t, k) return type(t) == "table" and t[k] or nil end,
            Read = function(o, m, ...) return o and o[m] and o[m](o, ...) end,
            Call = function(o, m, ...) return o and o[m] and o[m](o, ...) end,
            HasMethod = function(o, m) return o and type(o[m]) == "function" end,
            ReadableMethod = function(o, m) return o and type(o[m]) == "function" end,
            CanCreateRegions = function(o) return o ~= nil end,
            CanAccessFrame = function(o) return o ~= nil end,
            CanDecorate = function(o) return o ~= nil end,
            CanControl = function(o) return o ~= nil end,
            IsForbidden = function() return false end,
            HookScript = function(f, s, fn) f:HookScript(s, fn) end,
            ReduceArgs = function() end,
        },
        Cosmetics = {
            owners = {},
            Fade = function(obj, owner)
                faded[obj] = owner
                NS.Cosmetics.owners[obj] = owner
                obj:SetAlpha(0)
                return true
            end,
            FadeDecoration = function(obj, owner, claim)
                assert(claim, "the overlay was suppressed without a claim of the layout's own")
                suppressed[obj] = owner
                NS.Cosmetics.owners[obj] = owner
                obj:SetAlpha(0)
                return true
            end,
            ReleaseDecoration = function(obj, owner)
                if suppressed[obj] ~= owner then return end
                suppressed[obj], NS.Cosmetics.owners[obj] = nil, nil
                obj:SetAlpha(1)
            end,
            GetOwner = function(obj) return NS.Cosmetics.owners[obj] end,
            CaptureNativeAlpha = function() end,
            Restore = function(obj, owner)
                if NS.Cosmetics.owners[obj] == owner then
                    NS.Cosmetics.owners[obj] = nil
                    obj:SetAlpha(1)
                end
            end,
            RestoreOwner = function(owner)
                for obj, who in pairs(faded) do if who == owner then obj:SetAlpha(1) end end
            end,
        },
    }
    Load("MSUF_Suite_Skin/Adapters/GearGeometry.lua", "MSUF_Suite_Skin", NS)
    local geo = assert(suiteCore.Skin.CharacterGeometry)
    local plan = {
        width = 860, height = 552, strata = "HIGH", artLevel = 550,
        modelLevel = 570, slotLevel = 590, reportLevel = 610, closeLevel = 630,
        model = { x = 230, y = 130, width = 200, height = 310 },
        close = { x = 830, y = 2, size = 24 },
        slots = {
            { token = "HeadSlot", x = 20, y = 130, size = 30 },
            { token = "MainHandSlot", x = 20, y = 470, size = 30 },
        },
    }
    assert(geo.Apply(root, plan), "GearGeometry.Apply failed on Retail")
    assert(flyout:GetFrameLevel() == root:GetFrameLevel() + plan.closeLevel + 20,
        "EquipmentFlyoutFrame was not raised above the Suite panel")
    flyout:SetFrameLevel(50)
    flyout:Show()
    assert(flyout:GetFrameLevel() == root:GetFrameLevel() + plan.closeLevel + 20,
        "EquipmentFlyoutFrame OnShow hook did not keep flyout above the Suite panel")
    assert(retailTopLeft:GetAlpha() == 0 and suppressed[retailOverlay] ~= nil and retailOverlay:GetAlpha() == 0,
        "Retail global model background and pitch-black overlay were not suppressed")

    local surface = MakeRegion("Frame", root)
    local ok, modelAbove, slotsAbove = geo.SetGlass(root, surface, true, true, true, function() end)
    assert(ok and modelAbove and slotsAbove and root:GetAlpha() == 0
        and surface:IsIgnoringParentAlpha() and model:IsIgnoringParentAlpha()
        and flyout:IsIgnoringParentAlpha() and head:IsIgnoringParentAlpha(),
        "Retail Glass compositing did not isolate CharacterFrame while keeping surface, model, slots and flyout visible")
    assert(coverFn ~= nil, "Opening cover was not registered")
    geo.SetGlass(root, surface, false, false, false)
    assert(root:GetAlpha() == 1 and not surface:IsIgnoringParentAlpha(), "Disabling Retail Glass did not restore root alpha")

    geo.Release(root)
    assert(flyout:GetFrameLevel() == 50 and retailOverlay:GetAlpha() == 1,
        "GearGeometry.Release did not restore EquipmentFlyoutFrame level and Retail model overlay")
end

-- 3. View:RefreshAppearance skins the window shell BEFORE child surfaces (Glass ancestor guarantee).
local function TestShellFirstSkinOrder()
    _G.UIParent = MakeRegion("Frame")
    _G.CreateFrame = function(kind, _, parent) return MakeRegion(kind, parent) end
    local skinOrder = {}
    local viewNS = {
        Number = function(v) return type(v) == "number" and v or nil end,
        Public = function(v) return v ~= nil end,
        Text = function(s) return s end,
        Host = {
            Client = { isForever = false },
            InCombat = function() return false end,
            Shape = { IsExplicit = function() return false end, Family = function() return "round" end },
            ShapeArt = { WindowFor = function() return nil end },
            Skin = { CharacterGeometry = { SetGlass = function(_, _, on) return on == true, on == true, on == true end } },
        },
        Routing = { HoverGearTab = function() end, ReleaseGearClick = function() end },
        ModelControls = { Attach = function() end, Apply = function() end, CanBindUnit = function() return false end },
        TabOverflow = { Click = function() end, Layout = function() end, SelectionMovesTab = function() return false end },
        GroupLayout = { HeaderHeight = 20, Gap = 8, Refresh = function() end, SetReputationStyle = function() end,
            NewList = function(_, p) return { parent = p, scroll = MakeRegion("Frame", p), cards = {}, height = 300, offset = 0 } end },
        GearSetsView = { AttachRailTabs = function() end, UpdateRailTabs = function() end },
        Stats = {},
    }
    _G.MSUFSuite = {
        Suite = {
            CreateFrame = function(k, _, p) return MakeRegion(k, p) end,
            CreateTexture = function(p, _, l) return p:CreateTexture(nil, l) end,
            CreateFontString = function(p, _, l) return p:CreateFontString(nil, l) end,
            GlobalFontPath = function() return "font" end,
            SetFont = function() end,
            FontRevision = 1,
            GamepadUI = function() return false end,
            WindowOutline = { Paint = function() end },
            WindowGrip = { Bind = function() end },
            WindowCaption = {
                Dress = function(b) b.caption = { base = MakeRegion("Texture", b), fill = MakeRegion("Texture", b) } end,
                Paint = function() end, SetKind = function() end, SetHover = function() end,
            },
            CharacterHeader = {
                Width = 860, Height = 64, CaptionWidth = 90,
                Create = function(p) return { frame = MakeRegion("Frame", p), Settings = function() end, Paint = function() end } end,
            },
        },
    }
    viewNS.Suite = _G.MSUFSuite.Suite
    Load("MSUF_Suite_CharacterPanel/WindowControls.lua", "MSUF_Suite_CharacterPanel", viewNS)
    Load("MSUF_Suite_CharacterPanel/ViewWidgets.lua", "MSUF_Suite_CharacterPanel", viewNS)
    Load("MSUF_Suite_CharacterPanel/View.lua", "MSUF_Suite_CharacterPanel", viewNS)

    local native = MakeRegion("Frame")
    local plan = { width = 860, height = 552, strata = "HIGH", artLevel = 550, closeLevel = 630, reportLevel = 610 }
    local view = viewNS.View.New({ close = function() end }, nil, native, plan)
    view.frame:Show()
    local translucent = true
    local skin = {
        IsEnabled = function() return true end,
        HasTranslucentShell = function() return translucent end,
        GetColor = function() return .1, .1, .1, .8 end,
        SkinFrame = function(_, target, style)
            skinOrder[#skinOrder + 1] = { target = target, role = style.role }
            return true, "applied"
        end,
        SetActive = function() end,
        IsCurrent = function() return true end,
        RefreshAll = function() end,
        ReleaseAll = function() end,
    }
    view:RefreshAppearance(skin, {})
    assert(view.closeArt:GetWidth() == 22 and view.closeArt:GetHeight() == 22
        and view.window.maximize.points[1][4] == -22 and view.window.minimize.points[1][4] == -44,
        "Suite caption buttons did not match Blizzard windows' 22x22 spacing")
    assert(#skinOrder >= 3 and skinOrder[1].target == view.frame and skinOrder[1].role == "shell",
        "View:RefreshAppearance must skin the window shell first so nested panels see the glass ancestor")
    assert(view.glassLook == true and view.artMask:GetAlpha() == 0
        and view.headerFill:GetAlpha() < 1 and view.tabFill:GetAlpha() < 1
        and not view.closeArt.caption.base:IsShown(),
        "Retail Suite Character View did not apply Glass chrome when HasTranslucentShell() is true")
    translucent = false
    view:RefreshAppearance(skin, {})
    assert(view.glassLook == false and view.artMask:GetAlpha() == 1
        and view.headerFill:GetAlpha() == 1 and view.tabFill:GetAlpha() == 1
        and view.closeArt.caption.base:IsShown(),
        "Turning on solidSurfaces did not restore opaque Suite chrome")
end

-- Every part the Basic preview draws beside a slot keeps its own place: inside the window and its slot's card, off the
-- other slots and off the other parts. Texts count with their font size and .55 of it per letter (0 0 is the window's top left corner).
local function CheckBasicPlaces(win, view)
    local function Edges(region)
        if region == win then return 0, 0, win.width, win.height end
        local a, b, c, d, e = unpack(region.points[1])
        local relative, relativePoint, x, y = region.parent, a, b, c
        if type(b) == "table" then relative, relativePoint, x, y = b, c, d, e end
        local left, top, right, bottom = Edges(relative)
        x = (relativePoint:find("RIGHT") and right or relativePoint:find("LEFT") and left or (left + right) / 2) + (x or 0)
        y = (relativePoint:find("BOTTOM") and bottom or relativePoint:find("TOP") and top or (top + bottom) / 2) - (y or 0)
        local w, h = region.width, region.height
        if region.kind == "FontString" then
            w, h = #region.text * region.fontSize * .55, region.fontSize
            if region.ownWidth then w = math.min(w, region.ownWidth) end
        elseif #region.points == 2 then
            w = right - left - 2 * math.abs(x - left)
        end
        left = a:find("RIGHT") and x - w or a:find("LEFT") and x or x - w / 2
        top = a:find("BOTTOM") and y - h or a:find("TOP") and y or y - h / 2
        return left, top, left + w, top + h
    end
    local parts = {}
    local function Part(name, region, card)
        if not region:IsShown() then return end
        local left, top, right, bottom = Edges(region)
        assert(left >= 0 and top >= 0 and right <= win.width and bottom <= win.height,
            view .. ": " .. name .. " is outside the window")
        if card and card:IsShown() then
            local cardLeft, cardTop, cardRight, cardBottom = Edges(card)
            assert(left >= cardLeft and top >= cardTop and right <= cardRight and bottom <= cardBottom,
                view .. ": " .. name .. " is outside its row")
        end
        for _, other in ipairs(parts) do
            assert(left >= other.right or other.left >= right or top >= other.bottom or other.top >= bottom,
                view .. ": " .. name .. " covers " .. other.name)
        end
        parts[#parts + 1] = { name = name, left = left, top = top, right = right, bottom = bottom }
    end
    for index, slot in ipairs(win.slots) do
        if slot:IsShown() then
            Part("slot " .. index, slot)
            for _, field in ipairs({ "name", "ench", "track" }) do Part(field .. " " .. index, slot[field], slot.card) end
            for gem = 1, 2 do Part("gem " .. gem .. " of " .. index, slot.gems[gem], slot.card) end
        end
    end
    if not win.statsPane:IsShown() then return end
    Part("DR mark", win.drPill)
    for index, row in ipairs(win.statRows) do
        for _, field in ipairs({ "val", "sub", "dr" }) do Part("stat " .. field .. " " .. index, row[field]) end
    end
end

-- 4. Character Presets (CharacterPanelLooks) & Basic Live Preview (CharacterBasicPreview) on Retail & Forever.
local function TestPresetsAndBasicPreview(isForever)
    _G.CreateFrame = function(kind, _, parent) return MakeRegion(kind, parent) end
    _G.SetPortraitTexture = function() end
    _G.GetInventoryItemTexture = function() return 134400 end
    local suiteCfg = { enabled = true, mode = 2, showFullStats = true, showEquipmentSetsInOverview = true }
    local skinDB = {
        enabled = true, skins = {},
        theme = { solidSurfaces = false, shellOpacity = 0.92 },
        characterDetails = {
            enabled = true, view = "modern", inlineGear = true, wideLayout = true,
            showItemLevel = true, showEnchants = true, showGems = true, showUpgradeTrack = true, showDurability = true,
        },
        characterStats = { enabled = true, diminishingReturns = true },
    }
    local skinColors = { background = { .02, .02, .03, .82 }, surface = { .04, .05, .06, .78 }, card = { .05, .06, .07, .66 } }
    local applies, refreshes, notices = 0, 0, 0
    local engine = {
        DB = skinDB,
        Theme = { GetColor = function(k) local c = skinColors[k] if c then return c[1], c[2], c[3], c[4] end end },
        CharacterPanel = { Apply = function() applies = applies + 1 end },
        InspectPanel = { Apply = function() applies = applies + 1 end },
        GenericWindows = { IsCategoryEnabled = function(category) return category == "character" end },
        Registry = { NotifyListeners = function() notices = notices + 1 end },
    }
    local sampleText = {
        Intellect = "Intelligenz", DR = "DR*", ["40 rating"] = "40 Wertung", ["(0% DR)"] = "(0% DR*)",
        ["Crystalline Helm"] = "Kristalliner Helm", ["Ench. +"] = "VZ +", MAX = "MAX*", Mapko = "Mapko*",
        Mageko = "Do not translate player names",
    }
    local P = {
        Tr = function(s) return sampleText[s] or s end,
        T = {
            colors = { title = { 1, 1, 1, 1 }, accent = { .3, .6, 1, 1 } },
            ApplyBackdrop = function() end,
            Font = function(parent, _, text)
                local fs = parent:CreateFontString()
                fs:SetText(text)
                return fs
            end,
        },
        Suite = {
            Client = { isForever = isForever },
            CharacterPanelMode = { BASIC = 1, SUITE = 2 },
            GlobalFontPath = function() return "font" end,
            SetFont = function() end,
        },
        S = { SetFont = function(fs, _, size) fs.fontSize = size end },
        SkinPageKit = { Engine = function() return engine end, LoadedEngine = function() return engine end },
        Combat = function() return false end,
        Get = function(_, k) return suiteCfg[k] end,
        SetMany = function(_, patch) for k, v in pairs(patch) do suiteCfg[k] = v end return true end,
        WithHistory = function(_, _, fn) return fn() end,
        Refresh = function() refreshes = refreshes + 1 end,
    }
    dofile("tools/tests/suite_test_support.lua").IconSampling(".", P.Suite)
    Load("MSUF_Suite_Options/Pages/CharacterPanel/CharacterBasicPreview.lua", "MSUF_Suite_Options", P)
    Load("MSUF_Suite_Options/Pages/CharacterPanel/CharacterPanelLooks.lua", "MSUF_Suite_Options", P)

    local spec = P.CharacterPanelLooks.Spec()
    local expectedCards = isForever and 4 or 6
    assert(#spec.looks == expectedCards, "unexpected preset count for flavor")
    -- Apply Basic Enhanced preset and verify both Suite & Skin DB state.
    assert(spec.write("Basic Enhanced", spec.values("basicEnhanced")))
    assert(suiteCfg.enabled == true and suiteCfg.mode == 1 and skinDB.characterDetails.view == "classic"
        and skinDB.characterDetails.showItemLevel == true and skinDB.characterDetails.showDurability == true
        and applies >= 1 and refreshes >= 1,
        "Basic Enhanced preset did not apply classic view and gear details")
    -- Toggle a granular chip off.
    local chips = spec.rows[1].items
    local durChip
    for _, c in ipairs(chips) do if c.key == "showDurability" then durChip = c end end
    assert(durChip and durChip.get() == true, "Durability chip missing or wrong state")
    durChip.set(false)
    assert(skinDB.characterDetails.showDurability == false and skinDB.characterDetails.showItemLevel == true,
        "Durability chip did not toggle independently")
    -- With Skin Blizzard windows off a chip stores its value and leaves the native windows alone.
    skinDB.blizzardWindowsEnabled, applies, notices = false, 0, 0
    durChip.set(true)
    assert(skinDB.characterDetails.showDurability == true and notices == 1 and applies == 0,
        "a chip skinned the Blizzard windows although their skin is off")
    skinDB.blizzardWindowsEnabled = true
    durChip.set(false)
    assert(applies == 2, "a chip did not reach the skinned Character and Inspect windows")
    -- Apply Blizzard preset.
    assert(spec.write("Blizzard", spec.values("blizzard")))
    assert(suiteCfg.enabled == false, "Blizzard preset did not disable Character Panel")

    -- Verify Basic preview renders & reacts to solidSurfaces (Glass vs Solid).
    local ui = { host = MakeRegion("Frame"), mode = "own", sample = { own = { name = "Mageko" } } }
    ui.host:SetSize(700, 460)
    local h1 = P.CharacterBasicPreview.Paint(ui, { enabled = true, mode = 1 }, 680)
    local glassAlpha = ui.basicWindow.bg.color[4]
    local win = ui.basicWindow
    assert(win.title:GetText() == "Mageko" and win.statRows[1].label:GetText() == "Intelligenz",
        "Basic preview must localize stat labels and leave the sample player name alone")
    if not isForever then
        assert(win.drPill:GetText() == "DR*" and win.statRows[4].sub:GetText() == "40 Wertung"
            and win.statRows[4].dr:GetText() == "(0% DR*)", "Basic stats kept English annotations")
        assert(win.slots[1].track:GetText() == "4/8"
            and win.slots[4].track:GetText() == "MAX*", "Basic gear labels or numeric upgrade steps changed")
        local saved = skinDB.characterDetails.view
        local trial = { enabled = true, mode = 1, previewCharacterView = "list" }
        P.CharacterBasicPreview.Paint(ui, trial, 680)
        assert(not ui.basicWindow.model:IsShown() and skinDB.characterDetails.view == saved, "list hover missed Basic")
        assert(win.slots[1].name:IsShown() and win.slots[1].name:GetText() == "Kristalliner Helm",
            "list hover kept English gear names")
        trial.previewCharacterView = "classic"
        P.CharacterBasicPreview.Paint(ui, trial, 680)
        assert(ui.basicWindow.model:IsShown() and skinDB.characterDetails.view == saved, "classic hover missed Basic")
        assert(win.slots[1].ench:GetText() == "VZ +", "compact enchant sample kept English annotation")
        local details, wide = skinDB.characterDetails, skinDB.characterDetails.wideLayout
        details.wideLayout = true
        for _, view in ipairs({ "modern", "list", "classic", "list" }) do
            trial.previewCharacterView = view
            P.CharacterBasicPreview.Paint(ui, trial, 680)
            assert(win.slots[2].gems[2]:IsShown() and win.slots[1].ench:IsShown() and win.slots[1].track:IsShown()
                and win.width == (view == "modern" and 760 or view == "list" and 380 or 540), "fixture: not the full " .. view)
            CheckBasicPlaces(win, view)
        end
        -- "Inline gear" off takes the gear info with its cards, not the wide window (GearAnnotations.lua LayoutEnabled).
        trial.previewCharacterView = "modern"
        details.inlineGear = false
        P.CharacterBasicPreview.Paint(ui, trial, 680)
        local first = win.slots[1]
        assert(win.width == 760, "Inline gear off: the preview shrank to " .. win.width .. " while the game's window stays wide")
        assert(first:IsShown() and not first.card:IsShown() and not first.name:IsShown() and not first.ench:IsShown(),
            "Inline gear off: the preview kept gear info beside the slots")
        details.wideLayout = false
        P.CharacterBasicPreview.Paint(ui, trial, 680)
        assert(win.width == 540, "Wide layout off: the preview stayed wide")
        details.wideLayout, details.inlineGear = wide, true
    end
    skinDB.theme.solidSurfaces = true
    local h2 = P.CharacterBasicPreview.Paint(ui, { enabled = true, mode = 1 }, 680)
    local solidAlpha = ui.basicWindow.bg.color[4]
    assert(h1 > 0 and h2 > 0 and glassAlpha < 0.85 and solidAlpha == 1,
        "Basic live preview did not distinguish Glass translucency from solidSurfaces")
    local cardHost = MakeRegion("Frame")
    cardHost:SetSize(250, 136)
    spec.paint(nil, cardHost, spec.values("basicEnhanced"))
    assert(cardHost.characterBasicMini and cardHost.characterBasicMini:IsShown(), "Basic preset mini card did not paint")
    assert(cardHost.characterBasicMini.title:GetText() == "Mapko*", "preset card skipped the localized sample name")
    -- While the module is enabled, the Blizzard card's explicit enabled=false paints Blizzard's own palette.
    suiteCfg.enabled = true
    spec.paint(nil, cardHost, spec.values("blizzard"))
    local mini = cardHost.characterBasicMini
    assert(mini and mini:IsShown() and mini.bg.color[1] > 0.05 and not mini.slots[1].ilvl:IsShown(),
        "Blizzard preset card painted the skinned window while Character Panel was enabled")
    suiteCfg.enabled = false
    spec.paint(nil, cardHost, spec.values("basicEnhanced"))
    assert(math.abs(mini.bg.color[1] - 0.02) < 0.001,
        "Basic Enhanced card lost its explicit enabled=true while Character Panel was disabled")
    spec.paint(nil, cardHost, spec.values("suite"))
    assert(cardHost.characterSuiteMini and cardHost.characterSuiteMini:IsShown(), "Suite preset mini card did not paint")

    -- Modern player slots still render inline gear when the shared Classic/Inspect switch is off.
    local d = skinDB.characterDetails
    suiteCfg.enabled, suiteCfg.mode = true, 1
    d.view, d.enabled, d.inlineGear = "modern", false, true
    d.showItemLevel, d.showDurability, d.showEnchants, d.showGems, d.showUpgradeTrack = true, true, true, true, true
    local function Paint(scope, view)
        ui.mode = scope
        P.CharacterBasicPreview.Paint(ui, { enabled = suiteCfg.enabled, mode = 1, previewCharacterView = view }, 680)
    end
    local chest = win.slots[5]
    Paint("own")
    assert(chest.ilvl:IsVisible() and chest.ilvl:GetText() == "124" and chest.dur:IsVisible() and chest.dur:GetText() == "75%",
        "Modern player preview lost level or durability with details off")
    local samples = {
        showItemLevel = chest.ilvl, showDurability = chest.dur, showEnchants = chest.ench,
        showGems = win.slots[2].gems[2], showUpgradeTrack = not isForever and chest.track or nil,
    }
    local function CheckSamples(active, inspect)
        for key, region in pairs(samples) do
            local visible = active and not (inspect and key == "showDurability")
            assert((region:IsVisible() == true) == visible, "wrong slot sample for " .. key)
        end
        assert(chest.ilvlBg:IsShown() == chest.ilvl:IsShown() and chest.durBg:IsShown() == chest.dur:IsShown())
        assert(not isForever or not chest.track:IsShown())
    end
    CheckSamples(true)
    local count = 0
    for _, chip in ipairs(chips) do
        if samples[chip.key] then
            count = count + 1
            assert(chip.get(), "Modern chip disagrees with visible " .. chip.key)
            chip.set(false)
            Paint("own")
            assert(not chip.get() and d[chip.key] == false and d.enabled == false)
            for key, region in pairs(samples) do
                assert((region:IsVisible() == true) == (key ~= chip.key), "chip affected wrong sample " .. key)
            end
            chip.set(true)
            Paint("own")
            assert(chip.get() and d[chip.key] and d.enabled == false, "Modern chip enabled Inspect " .. chip.key)
            CheckSamples(true)
        end
    end
    assert(count == (isForever and 4 or 5))
    Paint("inspect")
    CheckSamples(false, true)
    d.enabled = true
    Paint("inspect")
    CheckSamples(true, true)
    d.enabled = false
    Paint("own", "classic")
    CheckSamples(false)
    assert(d.view == "modern" and durChip.get())
    if not isForever then
        d.view = "list"
        Paint("own")
        CheckSamples(false)
        assert(not durChip.get())
    end
    d.view = "classic"
    Paint("own", "modern")
    CheckSamples(true)
    assert(d.view == "classic" and not durChip.get())
    durChip.set(true)
    assert(d.enabled and durChip.get(), "Classic chip must enable details")
    d.enabled = false
    spec.paint(nil, cardHost, { enabled = true, mode = 1, view = "modern", detailsEnabled = false, inlineGear = true })
    assert(mini.slots[5].ilvl:IsVisible() and mini.slots[5].dur:IsVisible() and d.view == "classic")
    d.view, d.inlineGear = "modern", false
    Paint("own")
    CheckSamples(false)
    assert(not durChip.get())
    P.Combat = function() return true end
    durChip.set(true)
    assert(not d.inlineGear and not d.enabled)
    P.Combat = function() return false end
    durChip.set(true)
    assert(d.inlineGear and not d.enabled and durChip.get())
    suiteCfg.enabled = false
    Paint("own")
    CheckSamples(false)
    durChip.set(false)
    assert(not durChip.get() and d.showDurability)
    suiteCfg.enabled, suiteCfg.mode = true, 2
    assert(not durChip.get(), "Suite chip ignored the shared details switch")
    durChip.set(true)
    assert(d.enabled and durChip.get(), "Suite chip must enable details")
end

-- 5. Professions & PvP click openers + Currency right-click "Track this currency in bag" (Retail & Forever).
local function TestProfessionsPvPAndBagCurrency(isForever)
    local combat, gamepad, bagsOn, bagsAvail = false, false, false, true
    local bagConfig = { enabled = false, currencyIDs = "" }
    local bagReads = 0
    local charConfig = { currencyFavorites = "" }
    local openedSkill, bookToggles, nativeToggles, visCalls = nil, 0, {}, {}
    local openedMenu

    _G.wipe = Wipe
    _G.TRADE_SKILLS = "Professions"
    _G.PVP_RANK_0_NAME = "Unranked"
    _G.IsModifiedClick = function() return false end
    _G.HandleModifiedItemClick = function() return false end
    _G.hooksecurefunc = function(a, b, c)
        if type(a) == "table" then
            local orig = a[b]
            a[b] = function(...) local r = orig and orig(...) or nil c(...) return r end
        else
            local orig = _G[a]
            _G[a] = function(...) local r = orig and orig(...) or nil b(...) return r end
        end
    end
    local root = MakeRegion("Frame")
    local paperDoll = MakeRegion("Frame", root)
    local pvpRank = MakeRegion("Frame", root)
    pvpRank:Hide()
    root.activeSubframe = "PaperDollFrame"
    function root:ShowSubFrame(name)
        self.activeSubframe = name
        paperDoll:SetShown(name == "PaperDollFrame")
        pvpRank:SetShown(name == "PVPRankFrame")
    end
    _G.CharacterFrame, _G.PaperDollFrame, _G.PVPRankFrame = root, paperDoll, pvpRank
    _G.ToggleCharacter = function(name, onlyShow)
        nativeToggles[#nativeToggles + 1] = { name, onlyShow }
        root:ShowSubFrame(name)
    end
    _G.PaperDollFrame_SetSidebar = function() end
    _G.C_TradeSkillUI = {
        OpenTradeSkill = function(line)
            openedSkill = line
            if isForever then return line == 2948 end
            return line == 197
        end,
    }
    _G.ProfessionsBookFrame = MakeRegion("Frame")
    _G.ProfessionsBookFrame:Hide()
    _G.ProfessionsFrame = MakeRegion("Frame")
    _G.ProfessionsFrame:Hide()
    _G.ProfessionsFrame.BookPage = MakeRegion("Frame", _G.ProfessionsFrame)
    _G.ProfessionsFrame.BookPage:Hide()
    _G.ToggleProfessionsBook = function()
        bookToggles = bookToggles + 1
        if isForever then
            _G.ProfessionsFrame:Show()
            _G.ProfessionsFrame.BookPage:Show()
        else
            _G.ProfessionsBookFrame:Show()
        end
    end
    -- Called by an addon, the PvP window keeps a tainted queue selection and Join Battle is blocked.
    _G.PVEFrame_ShowFrame = not isForever and function() error("the Suite opened the PvP window from its own call") end or nil
    _G.TogglePVPUI, _G.TogglePVPFrame = _G.PVEFrame_ShowFrame, nil
    _G.GetProfessions = function() return 1, nil, nil, 4, 5 end
    _G.GetProfessionInfo = function(idx)
        if idx == 1 then return "Tailoring", nil, 50, 75, nil, nil, isForever and 2948 or 197 end
        if idx == 4 then return "Fishing", nil, 20, 75, nil, nil, isForever and 2943 or 356 end
        if idx == 5 then return "Cooking", nil, 30, 75, nil, nil, isForever and 2939 or 185 end
    end
    _G.C_SkillInfo = isForever and {
        GetNumSkillLines = function() return 5 end,
        GetSkillLineInfo = function(i)
            if i == 1 then return { name = "Professions", skillID = 11, parentSkillLineID = 0, isHeader = true, isCollapsed = false } end
            if i == 2 then return { name = "Tailoring", skillID = 197, skillLineCategoryID = 11, parentSkillLineID = 0, rank = 50, maxRank = 75 } end
            if i == 3 then return { name = "Fishing", skillID = 356, skillLineCategoryID = 9, parentSkillLineID = 0, rank = 20, maxRank = 75 } end
            if i == 4 then return { name = "Riding", skillID = 762, skillLineCategoryID = 9, parentSkillLineID = 0, rank = 75, maxRank = 75 } end
            return { name = "Defense", skillID = 95, skillLineCategoryID = 6, parentSkillLineID = 0, rank = 100, maxRank = 100 }
        end,
    } or nil
    _G.UnitDefenseSkill = isForever and function() return 100, 0 end or nil
    _G.C_MajorFactions = isForever and {
        GetMajorFactionProgressionInfo = function() return { renownLevel = 4, renownReputationEarned = 10, renownLevelThreshold = 100, maxLevel = 14 } end,
    } or nil
    _G.GetCurrentArenaSeason = isForever and function() return 1 end or nil
    _G.UnitHonorLevel = function() return 15 end
    _G.UnitHonor = function() return 1200 end
    _G.UnitHonorMax = function() return 8800 end
    _G.UnitName = function() return "Mageko" end
    _G.canaccesstable, _G.BreakUpLargeNumbers = function() return true end, tostring
    local currencies = { { name = "Season", isHeader = true, isHeaderExpanded = true, currencyListDepth = 0 },
        { name = "Crests", currencyID = 2815, quantity = 1 }, { name = "Badges", currencyID = 3, quantity = 1 } }
    _G.C_CurrencyInfo = {
        IsAccountCharacterCurrencyDataReady = function() return true end, GetCurrencyFilter = function() return 1 end,
        GetCurrencyListSize = function() return #currencies end, GetCurrencyListInfo = function(index) return currencies[index] end,
    }

    local ns = {
        Host = {
            Client = { isForever = isForever },
            InCombat = function() return combat end,
            IsCombatLocked = function() return combat end,
            Safety = { HookScript = function(f, s, fn) f:HookScript(s, fn) end },
            CharacterBindings = { Native = {}, RefreshLabels = function() end },
        },
        Suite = {
            GamepadUI = function() return gamepad end,
            CanOpenNativeWindow = function() return not combat and not gamepad end,
            Finish = function(fn, ...) return true, fn(...) end,
            Dispatch = function(fn, ...) return fn(...) end,
            Config = function(id)
                if id == "bags" then bagReads = bagReads + 1 return bagConfig end
                return charConfig
            end,
            Availability = function(id) return id ~= "bags" or bagsAvail end,
            Set = function(id, key, value)
                if id == "bags" then bagConfig[key] = value else charConfig[key] = value end
            end,
            ContextMenu = function(_, build, arg)
                local itemsOut = {}
                local menu = {
                    CreateButton = function(_, text, fn, data)
                        local opt = { kind = "button", text = text, fn = fn, data = data, enabled = true }
                        function opt:SetEnabled(v) self.enabled = v == true end
                        itemsOut[#itemsOut + 1] = opt
                        return opt
                    end,
                    CreateCheckbox = function(_, text, get, fn, data)
                        local opt = { kind = "checkbox", text = text, get = get, fn = fn, data = data, enabled = true }
                        function opt:SetEnabled(v) self.enabled = v == true end
                        itemsOut[#itemsOut + 1] = opt
                        return opt
                    end,
                }
                build(nil, menu, arg)
                openedMenu = itemsOut
            end,
        },
        Number = function(v) return type(v) == "number" and v or nil end,
        String = function(v) return type(v) == "string" and v or nil end,
        Public = function(v) return not Secrets.IsSecret(v) end,
        Text = function(s) return s end,
        Reputation = { OptionsKey = function() return "r" end },
    }
    Load("MSUF_Suite_CharacterPanel/Stats.lua", "MSUF_Suite_CharacterPanel", ns)
    Load("MSUF_Suite_CharacterPanel/Pages.lua", "MSUF_Suite_CharacterPanel", ns)
    Load("MSUF_Suite_CharacterPanel/Routing.lua", "MSUF_Suite_CharacterPanel", ns)
    Load("MSUF_Suite_CharacterPanel/CurrencyControls.lua", "MSUF_Suite_CharacterPanel", ns)
    Load("MSUF_Suite_CharacterPanel/Currency.lua", "MSUF_Suite_CharacterPanel", ns)
    ns.Routing.Sync(function(shown) visCalls[#visCalls + 1] = shown or false end, function() end)

    -- Skills / Professions click actions.
    local skillGroups = ns.Pages.Read("skills", {}, {})
    local tailoringRow, fishingRow, ridingRow, defenseRow
    for _, g in ipairs(skillGroups) do
        for _, r in ipairs(g.rows) do
            if r.label == "Tailoring" then tailoringRow = r
            elseif r.label == "Fishing" then fishingRow = r
            elseif r.label == "Riding" then ridingRow = r
            elseif r.label == "Defense" then defenseRow = r end
        end
    end
    assert(tailoringRow and tailoringRow.action and tailoringRow.action.openKind == "profession",
        "Tailoring row missing profession open action")
    assert(fishingRow and fishingRow.action and fishingRow.action.openKind == "profession",
        "Fishing row missing profession open action")
    if isForever then
        assert(ridingRow and ridingRow.action == nil and defenseRow and defenseRow.action == nil,
            "Forever non-profession skills (Riding/Defense) must not open Professions")
    else
        assert(skillGroups[1].action and skillGroups[1].action.openKind == "professionsBook",
            "Retail Professions group header missing Professions Book action")
    end
    assert(ns.Routing.OpenAction(tailoringRow.action) and openedSkill == (isForever and 2948 or 197),
        "Clicking Tailoring did not open Tailoring trade skill")
    -- Neither load-on-demand window exists before the bootstrap's first call.
    local book, frame, toggle = ProfessionsBookFrame, ProfessionsFrame, ToggleProfessionsBook
    ProfessionsBookFrame, ProfessionsFrame = nil, nil
    ToggleProfessionsBook = function()
        if isForever then ProfessionsFrame = frame else ProfessionsBookFrame = book end
        toggle()
    end
    assert(ns.Routing.OpenAction(fishingRow.action) and bookToggles == 1,
        "Clicking Fishing did not fall back to Professions Book")
    assert(ns.Routing.OpenAction(fishingRow.action) and bookToggles == 1,
        "Clicking Fishing while Professions Book is already shown toggled it closed")

    -- An embedded frame can exist before its book page. Never inspect a hidden visibility value.
    local page = frame.BookPage
    ProfessionsBookFrame, ProfessionsFrame, frame.BookPage = nil, frame, nil
    ToggleProfessionsBook = function() bookToggles = bookToggles + 1 end
    assert(ns.Routing.OpenAction(fishingRow.action) and bookToggles == 2, "missing book page blocked opening")
    frame.BookPage, ProfessionsBookFrame = page, book
    local bookShown, frameShown = book.IsShown, frame.IsShown
    local hidden = Secrets.New("boolean")
    book.IsShown = function() return hidden end
    frame.IsShown = book.IsShown
    local stop = Secrets.Watch("MSUF_Suite_CharacterPanel/Routing.lua", { strict = true })
    assert(ns.Routing.OpenAction(fishingRow.action) and bookToggles == 3, "inaccessible book treated as visible")
    local errors = stop()
    assert(#errors == 0, table.concat(errors, ", "))
    book.IsShown, frame.IsShown, ToggleProfessionsBook = bookShown, frameShown, toggle

    -- Combat blocks profession opening.
    combat, openedSkill = true, nil
    assert(ns.Routing.OpenAction(tailoringRow.action) and openedSkill == nil, "Profession opened during combat")
    combat = false

    -- PvP click action (Retail -> a secure click on Blizzard's own buttons, Forever -> native PVPRankFrame handoff).
    local pvpGroups = ns.Pages.Read("pvp", {}, {})
    assert(pvpGroups[1].action and pvpGroups[1].action.openKind == "pvp"
        and pvpGroups[1].rows[1].action and pvpGroups[1].rows[1].action.openKind == "pvp",
        "PvP group/rows missing PvP open action")
    assert(ns.Routing.OpenAction(pvpGroups[1].rows[1].action))
    local function Prepared(action, mouse, embedded)
        local row = { action = action, view = { embedded = embedded }, attributes = { type = "old", macrotext = "old" } }
        function row:SetAttribute(name, value) self.attributes[name] = value end
        ns.Routing.PrepareClick(row, mouse or "LeftButton")
        assert(row.attributes.type == (row.attributes.macrotext and "macro" or nil), "a report row kept an old click")
        return row.attributes.macrotext
    end
    if isForever then
        assert(not Prepared(pvpGroups[1].action), "Forever has no group finder window to click")
        assert(#nativeToggles == 1 and nativeToggles[1][1] == "PVPRankFrame" and nativeToggles[1][2] == true
            and visCalls[#visCalls] == false and ns.Routing.Shown() == nil,
            "Forever PvP click did not hand off cleanly to native PVPRankFrame")
        root:ShowSubFrame("PaperDollFrame")
        assert(ns.Routing.Shown() == root, "Returning from Forever native PVPRankFrame did not restore Suite routing")
    else
        local window, finder, tab, locked = MakeRegion("Frame"), MakeRegion("Button"), MakeRegion("Button"), false
        function finder:IsEnabled() return not locked end
        _G.PVEFrame, _G.LFDMicroButton, _G.PVEFrameTab2 = window, finder, tab
        window:Hide()
        local pvp = pvpGroups[1].action
        for _, action in ipairs({ pvp, pvpGroups[1].rows[1].action }) do
            assert(Prepared(action) == "/click LFDMicroButton\n/click PVEFrameTab2",
                "a Retail PvP row or header does not click Blizzard's own buttons")
        end
        window:Show()
        assert(Prepared(pvp) == "/click PVEFrameTab2", "the click would close an open group finder")
        window:Hide()
        assert(not Prepared(pvp, "RightButton") and not Prepared(pvp, nil, true) and not Prepared(tailoringRow.action),
            "a right click, the options preview or another row opens the PvP window")
        locked = true
        assert(not Prepared(pvp), "a player without the group finder was sent into it")
        locked = false
        tab:Hide()
        assert(not Prepared(pvp), "the click used a PvP tab that Blizzard hides")
        tab:Show()
        combat = true
        assert(not Prepared(pvp), "a PvP click was prepared in combat")
        combat, gamepad = false, true
        assert(not Prepared(pvp), "a PvP click was prepared under the Gamepad UI")
        gamepad = false
    end

    -- Currency right-click -> "Track this currency in bag" gated on Bags module enabled.
    local module = {
        tab = "currency", config = charConfig,
        view = { frame = MakeRegion("Frame"), IsMinimized = function() return false end, ShowCurrency = function() end },
    }
    local function Painted(name)
        ns.Currency.Paint(module, false)
        for _, group in ipairs(module.currencies.groups) do
            if group.title == name then return group end
            for _, row in ipairs(group.rows) do if row.name == name then return row end end
        end
    end
    local function RightClick(name)
        local target = assert(Painted(name), name .. " is not listed")
        openedMenu = nil
        ns.Currency.Click(module.currencies, target.action, {}, "RightButton")
    end
    -- Bags OFF -> no bag tracking option.
    bagConfig.enabled = false
    RightClick("Crests")
    assert(openedMenu and #openedMenu == 1 and openedMenu[1].text == "Add to favorites",
        "Currency right-click missing its menu or showed bag tracking when Bags module is disabled")
    -- Bags ON but unavailable (conflict/addon off) -> still hidden.
    bagConfig.enabled, bagsAvail = true, false
    RightClick("Crests")
    assert(openedMenu and #openedMenu == 1, "Currency right-click showed bag tracking when Bags is unavailable")
    -- Bags ON and available -> checkbox shown, toggles bags.currencyIDs cleanly.
    bagsAvail, bagReads = true, 0
    RightClick("Crests")
    assert(bagReads == 1, "currency menu read the enabled bag profile twice")
    assert(openedMenu and #openedMenu == 2 and openedMenu[2].text == "Track this currency in bag"
        and openedMenu[2].enabled and openedMenu[2].get(openedMenu[2].data) == false,
        "Currency right-click missing enabled 'Track this currency in bag' checkbox")
    bagsAvail = false
    openedMenu[2].fn(openedMenu[2].data)
    assert(bagConfig.currencyIDs == "", "an open menu tracked a currency after Bags became unavailable")
    bagsAvail, bagReads = true, 0
    openedMenu[2].fn(openedMenu[2].data)
    assert(bagReads == 1, "currency toggle read the enabled bag profile twice")
    assert(bagConfig.currencyIDs == "2815", "Tracking currency did not write bags.currencyIDs")
    RightClick("Crests")
    assert(openedMenu[2].get(openedMenu[2].data) == true, "Tracked currency checkbox was not checked")
    openedMenu[2].fn(openedMenu[2].data)
    assert(bagConfig.currencyIDs == "", "Untracking currency did not remove it from bags.currencyIDs")
    -- 8 other currencies already tracked -> new currency checkbox disabled, existing stays enabled.
    bagConfig.currencyIDs = "1,2,3,4,5,6,7,8"
    RightClick("Crests")
    assert(openedMenu[2].enabled == false, "9th bag currency was not disabled at 8-currency cap")
    RightClick("Badges")
    assert(openedMenu[2].enabled == true and openedMenu[2].get(openedMenu[2].data) == true,
        "Already tracked bag currency could not be untracked at cap")
    -- Right-clicking a currency group header does not collapse it.
    RightClick("Season")
    assert(not openedMenu and Painted("Badges"), "Right-clicking a currency header collapsed it")
end

TestGearSwap()
TestRetailGlassAndFlyout()
TestShellFirstSkinOrder()
TestPresetsAndBasicPreview(false)
TestPresetsAndBasicPreview(true)
TestProfessionsPvPAndBagCurrency(false)
TestProfessionsPvPAndBagCurrency(true)
print("suite_character_presets_and_swap_contract OK")
