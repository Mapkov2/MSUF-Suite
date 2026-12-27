-- Character Panel OFF -> pure Blizzard style, and Retail/Forever Basic skinning
-- (host NineSlice/PortraitContainer/Bg/TopTileStreaks, Insets, weapon ornaments,
-- Forever AmmoSlot, non-Glass side tabs, TitleManagerPane, EquipmentManagerPane,
-- Forever side-pane details, and wide Shirt/Tabard spacing).
local root = assert(arg[1], "Suite root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local clock = 0
GetTime = function() return clock end
securecallfunction = function(callback, ...) return callback(...) end
InCombatLockdown = function() return false end
SlashCmdList = {}

------------------------------------------------------------------ 1. Controller
do
    local Suite, changed = {}, {}
    MSUF_NS = { Client = { Family = "Mainline", Flavor = "Mainline", IsRetail = true } }
    CreateFrame = function()
        return { SetScript = function() end, RegisterEvent = function() end,
            UnregisterEvent = function() end, UnregisterAllEvents = function() end }
    end
    Support.Load(root, "MSUF_Suite", Suite, "Core/Suite.lua", nil, "Mainline")
    assert(Suite.Database.Initialize(nil))
    local S = Suite.Suite
    S.Availability = function() return true end

    local cfg = S.Config("characterPanel")
    cfg.enabled, cfg.mode = false, Suite.CharacterPanelMode.SUITE
    Check(S.OwnsBlizzardSurface("characterWindow") == true, "disabled Character Panel did not claim pure Blizzard window")
    Check(S.OwnsBlizzardSurface("characterDossier") == false, "disabled Character Panel claimed Suite dossier")

    cfg.enabled, cfg.mode = true, Suite.CharacterPanelMode.BASIC
    Check(S.OwnsBlizzardSurface("characterWindow") == false, "Basic mode blocked skinning of Character window")
    Check(S.OwnsBlizzardSurface("characterDossier") == false, "Basic mode claimed Suite dossier")

    cfg.mode = Suite.CharacterPanelMode.SUITE
    Check(S.OwnsBlizzardSurface("characterWindow") == false, "Suite mode marked Character window as Blizzard-only")
    Check(S.OwnsBlizzardSurface("characterDossier") == true, "Suite mode did not claim Suite dossier")

    Suite.Skin = { SurfacesChanged = function(phase, surface, dependent)
        changed[#changed + 1] = phase .. ":" .. tostring(surface) .. "/" .. tostring(dependent)
    end }
    S.started = true
    S.NewContext = function() return { Release = function() end } end
    S.RefreshEditMover, S.UnregisterEditElements = function() end, function() end
    S.instances.characterPanel = { Enable = function() end, Refresh = function() end, Disable = function() end }
    cfg.enabled = false
    S.Apply("characterPanel")
    Check(table.concat(changed, ",") == "before:characterDossier/characterWindow,after:characterDossier/characterWindow",
        "Character Panel apply did not reconcile characterWindow dependent surface: " .. table.concat(changed, ","))
end

------------------------------------------------------------------ helpers
local function Texture(atlas, layer)
    return {
        atlas = atlas, layer = layer or "ARTWORK", alpha = 1, shown = true, points = {},
        GetObjectType = function() return "Texture" end,
        GetAtlas = function(self) return self.atlas end,
        GetDrawLayer = function(self) return self.layer end,
        GetAlpha = function(self) return self.alpha end,
        SetAlpha = function(self, value) self.alpha = value end,
        GetVertexColor = function(self) return 1, 1, 1, self.alpha end,
        SetVertexColor = function(self, _, _, _, a) self.alpha = a == nil and 1 or a end,
        SetColorTexture = function() end,
        ClearAllPoints = function(self) self.points = {} end,
        SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
        SetHeight = function(self, value) self.height = value end,
        SetDrawLayer = function(self, value) self.layer = value end,
        IsShown = function(self) return self.shown end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, value) self.shown = value end,
    }
end

local function Frame(regions, children)
    return {
        regions = regions or {}, children = children or {}, points = {},
        width = 540, height = 424, alpha = 1, shown = true, frameStrata = "MEDIUM", frameLevel = 10,
        GetObjectType = function() return "Frame" end,
        GetAlpha = function(self) return self.alpha end,
        SetAlpha = function(self, value) self.alpha = value end,
        GetParent = function(self) return self.parent end,
        GetRegions = function(self) return unpack(self.regions) end,
        GetChildren = function(self) return unpack(self.children) end,
        GetWidth = function(self) return self.width end,
        GetHeight = function(self) return self.height end,
        GetFrameStrata = function(self) return self.frameStrata end,
        SetFrameStrata = function(self, value) self.frameStrata = value end,
        GetFrameLevel = function(self) return self.frameLevel end,
        SetFrameLevel = function(self, value) self.frameLevel = value end,
        GetNumPoints = function(self) return #self.points end,
        GetPoint = function(self, index) return unpack(self.points[index]) end,
        ClearAllPoints = function(self) self.points = {} end,
        SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
        SetSize = function(self, w, h) self.width, self.height = w, h end,
        IsShown = function(self) return self.shown end,
        IsVisible = function(self) return self.shown end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        CreateTexture = function(self, _, layer)
            local tex = Texture(nil, layer)
            self.created = self.created or {}
            self.created[#self.created + 1] = tex
            return tex
        end,
        CreateFontString = function()
            return { SetPoint = function() end, SetWidth = function() end, SetText = function() end,
                SetTextColor = function() end, Show = function() end, Hide = function() end }
        end,
        HookScript = function(self, script, fn) self.scripts = self.scripts or {}; self.scripts[script] = fn end,
    }
end

local function ScrollList(rows)
    local box = Frame()
    box.rows = rows
    function box:HasView() return true end
    function box:ForEachFrame(cb) for _, row in ipairs(self.rows) do cb(row) end end
    function box:RegisterCallback(event, cb, owner) self.event, self.cb, self.owner = event, cb, owner end
    function box:UnregisterCallback(event, owner)
        if self.event == event and self.owner == owner then self.event, self.cb, self.owner = nil, nil, nil end
    end
    local bar = Frame()
    bar.thumb, bar.thumbTexture = Frame(), Texture()
    return box, bar
end

------------------------------------------------------------------ 2. Skin ownership & WindowFocusDiscovery
do
    local owned = { characterWindow = true, characterDossier = false }
    MSUFSuite = { Suite = { OwnsBlizzardSurface = function(surface) return owned[surface] == true end } }
    local tracked, disabledParts, appliedParts = {}, {}, {}
    local NS = {
        DB = { enabled = true, blizzardWindowsEnabled = true, skins = { blizzardWindows = true }, skinCategories = {} },
        Client = { HasAddOn = function() return true end, IsAddOnLoaded = function() return true end, isForever = false },
        IsCombatLocked = function() return false end,
        CombatGate = { RunOrDefer = function(_, cb) cb() end, Cancel = function() end },
        WindowControls = {
            TrackFocus = function(frame, owner) if frame then tracked[frame] = owner end end,
            DisableOwner = function() end, Attach = function() end,
        },
        WindowFocus = { ReleaseOwner = function() tracked = {} end },
        Cosmetics = { RestoreOwner = function() end },
        Surface = { Attach = function(frame) return frame end, SetVisible = function() end },
        Checkmarks = { TrackControlTree = function() end },
        TutorialPointers = { Enable = function() end, Disable = function() end },
        GenericWindows = {
            IsCategoryEnabled = function() return true end,
            ApplyAll = function() return true, "applied" end,
            Disable = function() return true end,
        },
        BlizzardCatalog = {
            entries = {
                { id = "character", category = "character", addon = "Blizzard_UIPanels_Game",
                    frames = { "CharacterFrame", "GearManagerPopupFrame" } },
                { id = "merchant", category = "npc", addon = "Blizzard_UIPanels_Game", frames = { "MerchantFrame" } },
            },
            IsEntryGlassReady = function() return true end,
        },
    }
    for _, part in ipairs({ "CommonArt", "DeepWindows", "SemanticHUD", "SharedChrome", "UIPanelButtons", "CommonMenus",
        "Commerce", "SocialUISkin", "MajorWindows", "LegacyWindows",
        "ForeverGroupFinder", "ForeverLegacyTree", "MacroWindow" }) do
        NS[part] = {
            Apply = function() appliedParts[part] = (appliedParts[part] or 0) + 1; return true end,
            Start = function() appliedParts[part] = (appliedParts[part] or 0) + 1; return true end,
            Disable = function() disabledParts[part] = (disabledParts[part] or 0) + 1; return true end,
        }
    end
    for _, part in ipairs({ "CharacterPanel", "InspectPanel" }) do
        NS[part] = {
            Apply = function()
                if NS.SuiteOwnership.Owns("characterWindow") then return true, "disabled" end
                appliedParts[part] = (appliedParts[part] or 0) + 1
                return true
            end,
            Disable = function() disabledParts[part] = (disabledParts[part] or 0) + 1; return true end,
        }
    end
    CharacterFrame, GearManagerPopupFrame, MerchantFrame = Frame(), Frame(), Frame()
    CreateFrame = function() return { SetScript = function() end, RegisterEvent = function() end, UnregisterEvent = function() end } end
    for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/Registry.lua", "Core/SuiteOwnership.lua",
        "Adapters/Blizzard.lua", "Rendering/WindowFocusDiscovery.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
    end

    Check(NS.SuiteOwnership.EntrySurface("character") == "characterWindow", "catalog entry 'character' did not map to characterWindow")
    Check(NS.Adapters.Apply("blizzardWindows") == true, "blizzardWindows failed when characterWindow was Blizzard-owned")
    Check(not appliedParts.CharacterPanel and not appliedParts.InspectPanel,
        "CharacterPanel or InspectPanel applied while Character Panel was disabled")
    Check(appliedParts.MacroWindow == 1, "MacroWindow was disabled alongside Character Panel")

    -- Turning Character Panel ON -> after phase rebuilds blizzardWindows and skins Character & Inspect.
    owned.characterWindow = false
    NS.SuiteOwnership.Refresh("after", "characterDossier", "characterWindow")
    Check(appliedParts.CharacterPanel == 1 and appliedParts.InspectPanel == 1,
        "enabling Character Panel did not restore Basic CharacterPanel/InspectPanel skinning")

    -- Turning Character Panel OFF again -> before phase releases Character & Inspect immediately.
    owned.characterWindow = true
    NS.SuiteOwnership.Refresh("before", "characterDossier", "characterWindow")
    Check(disabledParts.CharacterPanel == 2 and disabledParts.InspectPanel == 2
        and appliedParts.CharacterPanel == 1 and appliedParts.InspectPanel == 1,
        "disabling Character Panel did not immediately release CharacterPanel and InspectPanel")
end

------------------------------------------------------------------ 3. Retail Basic skinning
local function BuildPanelEnv(isForever, look)
    local owned = { characterWindow = false, characterDossier = false }
    MSUFSuite = { Suite = { OwnsBlizzardSurface = function(surface) return owned[surface] == true end } }
    ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
    hooksecurefunc = function(target, method, callback)
        if type(target) == "string" then return end
        local orig = target[method]
        if type(orig) ~= "function" then return end
        target[method] = function(...)
            local a, b, c = orig(...)
            callback(...)
            return a, b, c
        end
    end
    PanelTemplates_GetSelectedTab = function() return 1 end
    GetAverageItemLevel = function() return 125.94, 115.69 end
    PaperDollFrame_UpdateStats, PaperDollItemSlotButton_Update = function() end, function() end
    PaperDollFrame_UpdateSidebarTabs, SetPaperDollBackground = function() end, function() end
    InspectPaperDollItemSlotButton_Update, InspectSwitchTabs = function() end, function() end
    UIParent = { GetWidth = function() return 1920 end, GetHeight = function() return 1080 end, GetEffectiveScale = function() return 1 end }

    local surfaces = {}
    local NS = {
        Client = { isForever = isForever, isMainline = true, modernEquipment = not isForever,
            IsGamepadUI = function() return false end, IsAddOnLoaded = function() return true end },
        DB = { enabled = true, blizzardWindowsEnabled = true, skins = { blizzardWindows = true },
            theme = { look = look }, characterDetails = { view = "classic" }, characterStats = { enabled = false } },
        Theme = { IsSolidScope = function() return false end, GetColor = function() return 0.2, 0.7, 0.9, 1 end },
        Geometry = { ShapedWindows = function() return false end },
        Registry = {
            AddListener = function() end, QueueJob = function() end,
            GetSurface = function(target) return surfaces[target] end,
        },
        IsCombatLocked = function() return false end,
        CombatGate = { RunOrDefer = function(_, cb) cb() end, Cancel = function() end },
        GenericWindows = { IsCategoryEnabled = function() return true end, ApplyDescendant = function() return true end },
        WindowControls = { Attach = function() end },
        MenuMotion = { Track = function() end, Release = function() end },
        CharacterStats = { Apply = function() end, Disable = function() end, StylesRows = function() return false end },
        CharacterDetails = { Apply = function() end, Disable = function() end, views = {} },
        GearAnnotations = { IsWide = function() return false end },
        GearGeometry = { Owns = function() return false end, DeferStats = function() return false end },
        EQoLCharacter = { Apply = function() end, Disable = function() end },
        ControlSkin = {
            MarkFixedButtonSpec = function(spec) return spec end,
            ApplyButton = function(btn) btn.controlSkinned = true; return true end,
            ApplyPanelTab = function(tab) tab.tabSkinned = true; return true end,
        },
        IconSkin = { Apply = function(btn) btn.iconSkinned = true; return {} end },
        ScrollBarSkin = {
            PublicParts = function(bar)
                return { bar.thumb, bar.thumbTexture }, { kind = "minimal", thumb = bar.thumb, thumbRegions = { bar.thumbTexture } }
            end,
            Apply = function(bar) bar.skinned = true; return {} end,
        },
        Surface = {
            Attach = function(target, spec)
                local s = surfaces[target] or { fill = Texture(nil, "BACKGROUND"), edge = Texture(nil, "BORDER") }
                s.spec, s.visible = spec, true
                surfaces[target] = s
                target.surface = s
                return s
            end,
            SetVisible = function(target, visible) if surfaces[target] then surfaces[target].visible = visible end end,
            SetActive = function(target, active) target.active = active end,
        },
    }
    NS.Surface.Ensure = NS.Surface.Attach
    for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "../MSUF_Suite/Appearance/Cosmetics.lua",
        "Core/SuiteOwnership.lua", "Adapters/AdapterKit.lua", "Adapters/PaperDollChrome.lua",
        "Adapters/CharacterTabViews.lua", "Adapters/CharacterPanel.lua", "Adapters/InspectPanel.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
    end
    return NS, owned
end

do
    local NS, owned = BuildPanelEnv(false, "dark")
    local rootFrame = Frame()
    local sliceCorner = Texture("UI-Frame-PortraitMetal-CornerTopLeft", "OVERLAY")
    rootFrame.NineSlice = Frame({ sliceCorner })
    rootFrame.NineSlice.TopLeftCorner = sliceCorner
    local portraitTex = Texture(nil, "OVERLAY")
    rootFrame.PortraitContainer = Frame({ portraitTex })
    rootFrame.PortraitContainer.portrait = portraitTex
    rootFrame.Bg = Texture("UI-Background-Rock", "BACKGROUND")
    rootFrame.TopTileStreaks = Texture("_UI-Frame-TopTileStreaks", "BORDER")
    rootFrame.Background = Texture("character-panel-background", "BACKGROUND")
    local insetEdge = Texture("_UI-Frame-InnerTopTile", "BORDER")
    rootFrame.Inset = Frame()
    rootFrame.Inset.NineSlice = Frame({ insetEdge })
    rootFrame.Inset.NineSlice.TopEdge = insetEdge
    rootFrame.Inset.Bg = Texture("UI-Background-Marble", "BACKGROUND")
    local rightEdge = Texture("_UI-Frame-InnerTopTile", "BORDER")
    rootFrame.InsetRight = Frame()
    rootFrame.InsetRight.NineSlice = Frame({ rightEdge })
    rootFrame.InsetRight.NineSlice.TopEdge = rightEdge
    rootFrame.InsetRight.Bg = Texture("UI-Background-Marble", "BACKGROUND")
    CharacterFrame = rootFrame
    CharacterFrameTab1, CharacterFrameTab2, CharacterFrameTab3 = Frame(), Frame(), Frame()
    CharacterModelScene = Frame()
    CharacterStatsPane = Frame()
    CharacterStatsPane.ClassBackground = Texture()
    PAPERDOLL_SIDEBARS = { "Stats", "Titles", "Equipment" }
    PaperDollSidebarTabs = Frame()
    for i = 1, 3 do _G["PaperDollSidebarTab" .. i] = Frame() end

    local headSlot = Frame()
    headSlot.Icon, headSlot.IconBorder = Texture(), Texture()
    local headNormal = Texture("UI-Quickslot2", "ARTWORK")
    headSlot.GetNormalTexture = function() return headNormal end
    local headFrameArt = Texture("Char-LeftSlot", "BACKGROUND")
    CharacterHeadSlot, CharacterHeadSlotFrame = headSlot, headFrameArt

    local weaponWing = Texture("Char-Slot-Bottom-Left", "BACKGROUND")
    local weaponIcon, weaponBorder = Texture(nil, "BACKGROUND"), Texture(nil, "OVERLAY")
    local weaponNormal = Texture("UI-Quickslot2", "ARTWORK")
    local mhSlot = Frame({ weaponWing, weaponIcon, weaponBorder })
    mhSlot.Icon, mhSlot.IconBorder = weaponIcon, weaponBorder
    mhSlot.GetNormalTexture = function() return weaponNormal end
    local mhFrameArt = Texture("Char-BottomSlot", "BACKGROUND")
    CharacterMainHandSlot, CharacterMainHandSlotFrame = mhSlot, mhFrameArt

    local titleRow = Frame()
    titleRow.BgTop, titleRow.BgBottom, titleRow.BgMiddle, titleRow.Stripe = Texture(), Texture(), Texture(), Texture()
    local titleBox, titleBar = ScrollList({ titleRow })
    local gearRow = Frame()
    gearRow.BgTop, gearRow.BgBottom, gearRow.BgMiddle, gearRow.Stripe = Texture(), Texture(), Texture(), Texture()
    local gearBox, gearBar = ScrollList({ gearRow })
    PaperDollFrame = {
        TitleManagerPane = { ScrollBox = titleBox, ScrollBar = titleBar, IsVisible = function() return true end,
            IsShown = function() return true end },
        EquipmentManagerPane = { ScrollBox = gearBox, ScrollBar = gearBar, EquipSet = Frame(), SaveSet = Frame(),
            IsVisible = function() return true end, IsShown = function() return true end },
    }
    InspectFrame = Frame()
    InspectFrame.NineSlice, InspectFrame.PortraitContainer = Frame(), Frame()
    InspectFrame.Bg, InspectFrame.TopTileStreaks = Texture(), Texture()
    InspectFrameTab1, InspectFrameTab2, InspectFrameTab3 = Frame(), Frame(), Frame()
    InspectModelFrame = Frame()

    Check(NS.CharacterPanel.Apply("blizzardWindows") == true, "Retail CharacterPanel apply failed")
    Check(rootFrame.NineSlice:GetAlpha() == 0 and rootFrame.PortraitContainer:GetAlpha() == 0
        and not sliceCorner:IsShown() and sliceCorner:GetAlpha() == 0
        and not portraitTex:IsShown() and portraitTex:GetAlpha() == 0
        and not rootFrame.Bg:IsShown() and rootFrame.Bg:GetAlpha() == 0
        and not rootFrame.TopTileStreaks:IsShown() and rootFrame.TopTileStreaks:GetAlpha() == 0
        and not rootFrame.Background:IsShown() and rootFrame.Background:GetAlpha() == 0,
        "Retail CharacterFrame kept native NineSlice, PortraitContainer, Bg, TopTileStreaks or Background")
    Check(rootFrame.Inset.NineSlice:GetAlpha() == 0 and not insetEdge:IsShown() and not rootFrame.Inset.Bg:IsShown()
        and rootFrame.InsetRight.NineSlice:GetAlpha() == 0 and not rightEdge:IsShown()
        and not rootFrame.InsetRight.Bg:IsShown(),
        "Retail CharacterFrame Insets kept native NineSlice or Bg chrome")
    Check(not headFrameArt:IsShown() and not headNormal:IsShown() and not mhFrameArt:IsShown()
        and not weaponNormal:IsShown() and not weaponWing:IsShown() and weaponIcon:GetAlpha() == 1
        and weaponIcon:IsShown(),
        "Retail slot frame, NormalTexture or bottom weapon ornament stayed visible, or BACKGROUND item icon faded")
    -- Native repaints (SetAlpha(1), Show(), SetVertexColor(1,1,1)) cannot reveal concealed Retail chrome.
    for _, region in ipairs({ sliceCorner, portraitTex, rootFrame.Bg, rootFrame.TopTileStreaks,
        insetEdge, rightEdge, rootFrame.InsetRight.Bg, headFrameArt, headNormal, weaponWing }) do
        region:SetAlpha(1)
        region:SetVertexColor(1, 1, 1)
        region:Show()
        Check(not region:IsShown() and region:GetAlpha() == 0,
            "native repaint revealed concealed Retail CharacterFrame decoration")
    end
    Check(titleBox.event == ScrollBoxListMixin.Event.OnInitializedFrame and gearBox.event == titleBox.event
        and titleBox.cb and gearBox.cb, "recycled character sidebar rows lack their initialization callbacks")
    Check(titleBar.skinned and titleRow.surface and titleRow.BgTop:GetAlpha() == 0 and titleRow.Stripe:GetAlpha() == 0,
        "Retail TitleManagerPane rows or scrollbar stayed unskinned")
    Check(gearBar.skinned and gearRow.surface and gearRow.BgMiddle:GetAlpha() == 0
        and PaperDollFrame.EquipmentManagerPane.EquipSet.controlSkinned,
        "Retail EquipmentManagerPane rows, buttons or scrollbar stayed unskinned")
    Check(NS.SuiteOwnership.answers.characterDossier == false,
        "CharacterPanel apply did not seed characterDossier ownership state")

    -- InspectFrame also suppresses host NineSlice, PortraitContainer, Bg and TopTileStreaks.
    Check(NS.InspectPanel.Apply("blizzardWindows") == true, "Retail InspectPanel apply failed")
    Check(InspectFrame.NineSlice:GetAlpha() == 0 and InspectFrame.PortraitContainer:GetAlpha() == 0
        and InspectFrame.Bg:GetAlpha() == 0 and InspectFrame.TopTileStreaks:GetAlpha() == 0,
        "Retail InspectFrame kept native chrome")

    -- Disable + RestoreOwner brings 100% of native art back and unregisters sidebar callbacks.
    Check(NS.CharacterPanel.Disable("blizzardWindows") == true, "Retail CharacterPanel disable failed")
    Check(NS.InspectPanel.Disable("blizzardWindows") == true, "Retail InspectPanel disable failed")
    NS.Cosmetics.RestoreOwner("blizzardWindows")
    Check(rootFrame.NineSlice:GetAlpha() == 1 and rootFrame.PortraitContainer:GetAlpha() == 1
        and sliceCorner:IsShown() and sliceCorner:GetAlpha() == 1
        and portraitTex:IsShown() and portraitTex:GetAlpha() == 1
        and rootFrame.Bg:IsShown() and rootFrame.Bg:GetAlpha() == 1
        and rootFrame.TopTileStreaks:IsShown() and rootFrame.TopTileStreaks:GetAlpha() == 1
        and rootFrame.Inset.NineSlice:GetAlpha() == 1 and insetEdge:IsShown()
        and rightEdge:IsShown() and rootFrame.InsetRight.Bg:IsShown()
        and headNormal:IsShown() and headNormal:GetAlpha() == 1
        and weaponWing:IsShown() and weaponWing:GetAlpha() == 1
        and not titleBox.cb and not gearBox.cb,
        "disabling Retail CharacterPanel did not restore native chrome or unregister sidebar lists")

    -- With Character Panel OFF, direct Apply refuses.
    owned.characterWindow = true
    local ok, reason = NS.CharacterPanel.Apply("blizzardWindows")
    Check(ok == true and reason == "disabled" and rootFrame.NineSlice:GetAlpha() == 1,
        "Retail CharacterPanel activated while characterWindow was Blizzard-owned")
    local iok, ireason = NS.InspectPanel.Apply("blizzardWindows")
    Check(iok == true and ireason == "disabled" and InspectFrame.NineSlice:GetAlpha() == 1,
        "Retail InspectPanel activated while characterWindow was Blizzard-owned")
end

------------------------------------------------------------------ 4. Forever Basic skinning (non-Glass look)
do
    local NS = BuildPanelEnv(true, "dark")
    local rootFrame = Frame()
    rootFrame.width, rootFrame.height = 646, 540
    rootFrame.NineSlice, rootFrame.PortraitContainer = Frame(), Frame()
    rootFrame.LeftPaneHost, rootFrame.RightPaneHost = Frame(), Frame()
    local tabs = {}
    for i = 1, 6 do
        local tab = Frame()
        tab.Icon = Texture()
        tab.Background = Texture("common-sidetab")
        tab.SelectedTexture = Texture("common-sidetab-selected")
        tab.HighlightTexture = Texture("common-sidetab-hover")
        tabs[i] = tab
    end
    rootFrame.ModeTabs = Frame()
    rootFrame.ModeTabs.Tabs = tabs
    rootFrame.selectedTab = 1
    CharacterFrame = rootFrame
    CharacterModelScene = Frame()
    CharacterStatsPane = Frame()
    PAPERDOLL_SIDEBARS = { "Stats", "Equipment", "Titles", "Pet" }
    PaperDollSidebarTabs = Frame()
    for i = 1, 4 do _G["PaperDollSidebarTab" .. i] = Frame() end

    -- Forever AmmoSlot: GearSlotSmall + NormalTexture + child arrow atlas.
    local ammoBg = Texture("UI-Character-Info-GearSlotSmall", "BACKGROUND")
    local ammoArrow = Texture("UI-Character-Info-GearSlot-Arrow", "OVERLAY")
    local ammoChild = Frame({ ammoArrow })
    local ammoNormal = Texture("UI-Quickslot2")
    local ammoSlot = Frame({ ammoBg }, { ammoChild })
    ammoSlot.GetNormalTexture = function() return ammoNormal end
    CharacterAmmoSlot = ammoSlot
    CharacterHeadSlot, CharacterMainHandSlot = nil, nil

    -- Forever EquipmentManagerPane + TitleManagerPane + Reputation side pane detail.
    local outfitCard = Texture("UI-Character-Info-OutfitCard", "BACKGROUND")
    local outfitIconFrame = Texture("UI-Character-Info-OutfitIcon-Frame", "ARTWORK")
    local gearRow = Frame({ outfitCard, outfitIconFrame })
    local gearBox, gearBar = ScrollList({ gearRow })
    local gearBorder = Texture("common-insideframe", "BORDER")
    local gearScrollLine = Texture("UI-Character-Info-ScrollLine", "BORDER")
    local newSet = Frame()
    newSet.StateTexture = Texture()
    local equipPane = Frame({ gearScrollLine })
    equipPane.Border, equipPane.ScrollBox, equipPane.ScrollBar = gearBorder, gearBox, gearBar
    equipPane.EquipSet, equipPane.SaveSet, equipPane.NewSet = Frame(), Frame(), newSet
    local titleBorder = Texture("common-insideframe", "BORDER")
    local titleRow = Frame()
    titleRow.Stripe = Texture("UI-Character-Info-Line-Bounce2")
    local titleBox, titleBar = ScrollList({ titleRow })
    local titlePane = Frame()
    titlePane.Border, titlePane.ScrollBox, titlePane.ScrollBar = titleBorder, titleBox, titleBar
    PaperDollFrame = { EquipmentManagerPane = equipPane, TitleManagerPane = titlePane }

    local repDetail = Frame()
    repDetail.Divider = Texture("UI-Character-Info-ScrollLine")
    repDetail.DescriptionScrollBar = Frame()
    repDetail.DescriptionScrollBar.thumb, repDetail.DescriptionScrollBar.thumbTexture = Frame(), Texture()
    ReputationFrame = Frame()
    ReputationFrame.parent = rootFrame
    ReputationFrame.ScrollBox = Frame()
    ReputationFrame.ReputationDetailFrame = repDetail
    CharacterStatsPaneScrollBox, CharacterStatsPanePetScrollBox = nil, nil

    Check(NS.CharacterPanel.Apply("blizzardWindows") == true, "Forever dark CharacterPanel apply failed")
    Check(rootFrame.ModeTabs.surface == nil, "Forever non-Glass ModeTabs still drew a slab behind the vertical rail")
    Check(tabs[1].surface and tabs[1].surface.fill.points[1][2] == tabs[1].Icon
        and tabs[1].HighlightTexture:GetAlpha() == 0,
        "Forever non-Glass mode tabs were not fitted to their icon or kept native hover art")
    Check(rootFrame.created and rootFrame.created[1].height == 19 and rootFrame.created[2].points[1][5] == -20,
        "Forever header bar did not align above LeftPaneHost")
    Check(ammoBg:GetAlpha() == 0 and ammoNormal:GetAlpha() == 0 and ammoArrow:GetAlpha() == 0,
        "Forever CharacterAmmoSlot retained native slot, quickslot or arrow art")
    Check(gearBorder:GetAlpha() == 0 and gearScrollLine:GetAlpha() == 0 and newSet.StateTexture:GetAlpha() == 0
        and outfitCard:GetAlpha() == 0 and outfitIconFrame:GetAlpha() == 0 and gearBar.skinned,
        "Forever EquipmentManagerPane retained native border, scroll line, NewSet art or outfit card")
    Check(titleBorder:GetAlpha() == 0 and titleRow.Stripe:GetAlpha() == 0 and titleBar.skinned,
        "Forever TitleManagerPane retained native border or title row stripe")
    Check(repDetail.Divider:GetAlpha() == 0 and repDetail.DescriptionScrollBar.skinned,
        "Forever CharacterFrameSidePaneTemplate detail kept native divider or unskinned scrollbar")
    ReputationFrame, CharacterAmmoSlot = nil, nil
end

print("Character Basic skin and Blizzard OFF contract: " .. checks .. " checks passed")
