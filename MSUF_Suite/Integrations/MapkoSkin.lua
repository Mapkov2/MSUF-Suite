local _, Suite = ...

-- The Suite owns the embedded skin engine's load boundary and uses its public
-- surface API for Suite modules. Legacy standalone MapkoSkin can finish a
-- running session, but the embedded engine is the normal next-login owner.
local Skin = { enabled = false }
Suite.Skin = Skin
local clients = {}
local appearanceHooked = false
-- The HUD modules read skin colors and fonts when they paint.
local SKINNED_HUD = { "objectives", "announcements", "characterPanel" }
-- Addons that restyle Blizzard's windows as the skin does (folder names).
local WINDOW_SKIN_ADDONS = { "ElvUI", "NDui", "Aurora", "DarkMode", "DaylightUI_Skins" }
-- The Suite's own skin engine while it is loaded.
local function LoadedEngine()
    local provider = _G.MapkoSkin
    return type(provider) == "table" and rawget(provider, "addonName") == "MSUF_Suite_Skin" and provider or nil
end

Skin.LoadedEngine = LoadedEngine

local tooltipBorder
local roundedContours = setmetatable({}, { __mode = "k" })
local contourShapes = setmetatable({}, { __mode = "k" })
local WINDOW_SHAPE = { role = "shell", border = 0 }

function Skin.TooltipTheme()
    local engine = LoadedEngine()
    if engine and engine.DB and engine.DB.enabled ~= false and Skin.enabled then return engine end
end

function Skin.LegacyTooltipLayout()
    local engine = LoadedEngine()
    if engine and engine.DB then return engine.DB.theme, engine.Database.GetActiveProfileName() end
end

function Skin.TooltipAppearanceChanged()
    local engine = Skin.TooltipTheme()
    if engine then engine.Registry.NotifyListeners("tooltipStyle", "tooltips") end
end
local function ChangesWindowShape(domain, key)
    return domain == "profile" or domain == "ready"
        or domain == "theme" and (key == "preset" or key == "look")
        or domain == "adapter" and key == "master"
        or domain == "geometry" and (key == "roundWindows" or key == "windowRadius" or key == "family")
end
-- The one control setting outside the window shape changes above: the shape of
-- the Suite's own controls (GetOwnedControlGeometry).
local function ChangesControlShape(domain, key)
    return domain == "geometry" and key == "controlShape"
end

local function HookOwnedAppearance(api)
    -- hooksecurefunc raises when the hooked field is not a function.
    if appearanceHooked or type(api.OnAppearanceChanged) ~= "function" then return end
    hooksecurefunc(api, "OnAppearanceChanged", function(_, domain, key)
        local controller = Suite.Suite
        -- Shapes routing (Core/Shape.lua) applies the modules that follow a Shapes change after its push.
        if not controller.started or domain == "geometry" and key == "suiteShapes" then return end
        for _, id in ipairs(SKINNED_HUD) do
            local state = controller.states[id]
            if state and state.active then controller.Apply(id) end
        end
        local bags = controller.states.bags
        if bags and bags.active and (domain == "theme" or domain == "color" or domain == "appearance"
            or domain == "geometry" or domain == "profile" or domain == "ready" or domain == "adapter" and key == "master") then
            local config = controller.Config("bags")
            if config.backpackBorderStyle ~= Suite.BagsBorderStyle.CUSTOM or ChangesWindowShape(domain, key) then
                controller.Apply("bags")
            end
        end
        local finder = controller.states.groupFinderTools
        if finder and finder.active and (ChangesWindowShape(domain, key) or ChangesControlShape(domain, key)) then
            controller.Apply("groupFinderTools")
        end
    end)
    appearanceHooked = true
end

function Skin.IsAvailable()
    local provider = _G.MapkoSkin
    return type(provider) == "table" and type(rawget(provider, "GetAPI")) == "function"
end

function Skin.GetWindowCaptionMode()
    local engine = LoadedEngine()
    local icons = engine and engine.DB and engine.DB.icons
    return icons and icons.windowActions and icons.windowActions.glyphMode or "windows"
end

function Skin.GetWindowGripStyle()
    local engine = LoadedEngine()
    local controls = engine and engine.DB and engine.DB.windowControls
    return Suite.WindowGrip.Normalize(controls and controls.gripStyle)
end

function Skin.GetWindowGripColor()
    local engine = LoadedEngine()
    if engine and engine.DB and engine.Theme then return engine.Theme.GetColor("text") end
    return 1, 1, 1
end

function Skin.LoadLegacyDatabase()
    if type(_G.MapkoSkinDB) == "table" then return true end
    local provider = _G.MapkoSkin
    if type(provider) == "table" and not rawget(provider, "migrationOnly") then return false end
    if not Suite.Client.HasAddOn("MapkoSkin") then return false end
    -- LoadAddOn reports a failed load in its results; the addon's own load
    -- errors go to the client error handler. The database decides success.
    _G.MSUFSuiteSkinMigrating = true
    C_AddOns.LoadAddOn("MapkoSkin")
    _G.MSUFSuiteSkinMigrating = nil
    return type(_G.MapkoSkinDB) == "table"
end

-- The Shapes page's families for the Skin's own windows and menus and for its buttons, switches and inputs (nil
-- keeps today's look, "square" drops the corner) and whether each is the target's own choice, which wins over the
-- Skin's Round all windows and its control shape; the windows' strength step 1-5 and slant lean 1-2. One settings
-- signal: each surface repaints at its next show (Surface.Ensure), none all at once. Values set before the engine
-- loads wait for it (PrepareSkinDatabase).
local suiteWindow, suiteControl, suiteSize, suiteLean, suiteOwnWindows, suiteOwnControls, suiteUnpushed
local function NotifySuiteShapes() LoadedEngine().Registry.NotifyListeners("geometry", "suiteShapes") end

-- The shapes are plain data and land at once, so a module that applies next
-- reads them, also at a login in combat; only the repaint signal waits for
-- the combat gate, which has its event frame once the engine (or Tooltips) loaded.
local function QueueSuiteShapes()
    local engine = suiteUnpushed and LoadedEngine()
    if not engine then return end
    suiteUnpushed = nil
    if engine.Geometry.SetSuiteShapes(suiteWindow, suiteControl, suiteSize, suiteLean, suiteOwnWindows, suiteOwnControls) then
        Suite.AppearancePrimitives.CombatGate.RunOrDefer("suiteShapes", NotifySuiteShapes)
    end
end

function Skin.ApplySuiteShapes(windowFamily, controlFamily, size, lean, ownWindows, ownControls)
    if suiteWindow == windowFamily and suiteControl == controlFamily and suiteSize == size and suiteLean == lean
        and suiteOwnWindows == ownWindows and suiteOwnControls == ownControls then
        return false
    end
    suiteWindow, suiteControl, suiteSize, suiteLean, suiteUnpushed = windowFamily, controlFamily, size, lean, true
    suiteOwnWindows, suiteOwnControls = ownWindows, ownControls
    QueueSuiteShapes()
    return true
end

local function PrepareSkinDatabase(provider)
    if type(provider.EnsureDatabaseReady) == "function" then provider.EnsureDatabaseReady() end
    QueueSuiteShapes()
end

function Skin.EnsureEngine()
    local provider = _G.MapkoSkin
    if type(provider) == "table" and rawget(provider, "addonName") == "MSUF_Suite_Skin" then
        PrepareSkinDatabase(provider)
        return true
    end
    if Skin.IsAvailable() and not rawget(provider, "migrationOnly") then return true, "legacy-session" end
    local importedLegacy = type(_G.MapkoSkinDB) == "table"
    -- The old addon is now load-on-demand. Load it only once as a data bridge:
    -- its skin hooks are suppressed by migrationOnly before PLAYER_LOGIN.
    if Suite.RootDB and not Suite.RootDB.skinMigrationDone then
        importedLegacy = Skin.LoadLegacyDatabase() or importedLegacy
    end
    local loaded, reason = C_AddOns.LoadAddOn("MSUF_Suite_Skin")
    local engine = LoadedEngine()
    if engine and Skin.IsAvailable() then
        PrepareSkinDatabase(engine)
        if importedLegacy and Suite.RootDB then Suite.RootDB.skinMigrationDone = true end
        return true -- Forever may return a diagnostic.
    end
    return false, tostring(reason or loaded or "skin-engine-unavailable")
end

function Skin.WindowsEnabled()
    local engine = LoadedEngine()
    return Skin.enabled and not (engine and engine.DB and engine.DB.enabled == false)
end

local function EnsureAppearanceHook(engine)
    if not appearanceHooked and engine and engine.GetAPI then
        local api = engine.GetAPI(2, 0)
        if api then HookOwnedAppearance(api) end
    end
end

-- Shapes for art the Suite draws itself beside skinned Blizzard windows,
-- resolved like the Skin's own surfaces. A spec keeps its table until a
-- setting Resolve reads for it changes (each spec names its border), so a
-- painter compares identity.
-- always: Shapes art ignores the Blizzard windows switch, not the Suite one
-- (with that off the engine loads mid-session, so art stays square).
local ownedShapes, ownedStamp = {}, {}
local function OwnedShape(spec, always)
    local engine = LoadedEngine()
    local db = engine and (always and Skin.enabled or Skin.WindowsEnabled()) and engine.Geometry and engine.DB
    local geometry = db and db.geometry
    if not geometry then return end
    EnsureAppearanceHook(engine)
    local stamp, revision, look = ownedStamp, engine.Geometry.SuiteRevision(), engine.Geometry.LookControlShape()
    if stamp[1] ~= engine or stamp[2] ~= geometry.family or stamp[3] ~= geometry.controlShape or stamp[4] ~= geometry.radius
        or stamp[5] ~= geometry.roundWindows or stamp[6] ~= geometry.windowRadius or stamp[7] ~= revision or stamp[8] ~= look then
        stamp[1], stamp[2], stamp[3], stamp[8] = engine, geometry.family, geometry.controlShape, look
        stamp[4], stamp[5], stamp[6], stamp[7] = geometry.radius, geometry.roundWindows, geometry.windowRadius, revision
        ownedShapes = {}
    end
    local shape = ownedShapes[spec]
    if not shape then
        shape = engine.Geometry.Resolve(spec)
        ownedShapes[spec] = shape
    end
    return shape
end

-- The skinned windows' shape while they take shaped corners (the Skin's Round
-- all windows or the Shapes page); nil while they are square.
function Skin.GetRoundedWindowGeometry()
    local engine = LoadedEngine()
    if engine and engine.Geometry and engine.Geometry.ShapedWindows() then return OwnedShape(WINDOW_SHAPE) end
end

-- Blizzard windows take this shell under the Skin (Adapters/CommonArt.lua
-- SHELL_SPEC, GenericWindowsFrames.lua RootSpec): 8 px corners of the family,
-- the window radius while rounded windows are on.
local OWNED_WINDOW = { role = "shell", radius = 8, border = 0 }
function Skin.GetOwnedWindowGeometry()
    return OwnedShape(OWNED_WINDOW)
end

-- A window or panel the Suite paints in a Shapes family at its strength step `size` (Geometry.SuiteWindowRadius;
-- `most`: corners at most that many px), lean 1-2, with the inverse mask the window focus cuts out, also while
-- Blizzard windows are unskinned; nil for square, with Skin Suite windows off or without the Skin addon: the caller
-- paints today's square art. Rounded takes the Skin's corner family. One spec per family, lean and corner px.
local SLANT_SHAPES, windowSpecs = { "slant1", "slant2" }, {}
function Skin.GetWindowShape(family, size, lean, most)
    local engine = LoadedEngine()
    local radius = engine and engine.Geometry and engine.Geometry.SuiteWindowRadius(family, size, most)
    if not radius then return nil end
    lean = lean == 2 and 2 or 1
    local slanted = family == "slanted"
    local key = (slanted and lean * 32 or 0) + radius
    local spec = windowSpecs[key]
    if not spec then
        spec = { role = "panel", shape = slanted and SLANT_SHAPES[lean] or nil, radius = radius, border = 0, outside = true }
        windowSpecs[key] = spec
    end
    return OwnedShape(spec, true)
end

-- Controls take the shape of the Skin's buttons in Blizzard windows
-- (CommonArt.lua BUTTON_SPEC: the control shape with 4 px corners, or the
-- Shapes page's), with a pill as tall as the control and a 1 px edge for a
-- selection. family "square" keeps the Skin's own control shape (today's
-- look), "rounded" a pill, "slanted" slanted caps of that lean (these two
-- also while Blizzard windows are unskinned).
local CONTROL_SHAPES = { rounded = { "pill", "pill" }, slanted = { "slantcap1", "slantcap2" } }
local ownedControls = {}
function Skin.GetOwnedControlGeometry(height, family, lean)
    local shapes = CONTROL_SHAPES[family]
    local shape = shapes and shapes[lean == 2 and 2 or 1]
    local key = shape or family == "square" and "square" or "follow"
    local byHeight = ownedControls[key]
    if not byHeight then
        byHeight = {}
        ownedControls[key] = byHeight
    end
    local spec = byHeight[height]
    if not spec then
        spec = { role = "button", shape = shape, useControlShape = shape == nil, skinControlShape = key == "square",
            radius = 4, border = 1, pillHeight = height }
        byHeight[height] = spec
    end
    return OwnedShape(spec, shape ~= nil)
end

-- Shapes a Suite texture with a geometry from the two getters above, its edge
-- (edge true: 1 px, 2: 2 px) or its fill: a white asset the caller tints with
-- SetVertexColor. Without a geometry the texture is plain again for the caller's colour.
function Skin.ShapeOwnedTexture(texture, geometry, edge)
    if not geometry then
        texture:ClearTextureSlice()
        texture:SetVertexColor(1, 1, 1, 1)
        return
    end
    local engine = LoadedEngine()
    if not engine then return end
    if edge == 2 then geometry = engine.Geometry.WithBorder(geometry, 2) end
    -- Always applied: the caller's square paint replaces the asset in between.
    engine.Geometry.ConfigureShape(texture, edge and geometry.hoverEdge or geometry.fill, geometry, true)
end

-- HUD fills reuse the Skin's sliced corners. shape: true for the owned
-- window shape, a geometry (GetWindowShape) or false for square. If the skin
-- is disabled or the panel turns square, discard the previous slice and tint.
function Skin.PaintPanelFill(texture, shape, previous, r, g, b, alpha)
    local geometry = shape
    if shape == true then geometry = Skin.GetOwnedWindowGeometry() end
    if geometry then
        Skin.ShapeOwnedTexture(texture, geometry)
        texture:SetVertexColor(r, g, b, alpha)
        return true
    end
    if previous then Skin.ShapeOwnedTexture(texture, nil) end
    texture:SetColorTexture(r, g, b, alpha)
    return false
end

-- Both the action bar editor and the HUD use this painter. shape: 1 square,
-- 2 the owned window shape, 3 a bar end (4 mirrored), 5 a medallion, or a
-- geometry (GetWindowShape). A straight four-edge border requires a
-- rectangular background. Restore the UVs when a mirrored cap becomes a plain
-- or skinned background again.
local BAR_END = "Interface\\AddOns\\MSUF_Suite\\Media\\BarEnd.tga"
local MEDALLION = "Interface\\AddOns\\MSUF_Suite\\Media\\BarMedallion.tga"
function Skin.PaintBarFill(texture, shape, previous, r, g, b, alpha)
    if previous and previous >= 3 then texture:SetTexCoord(0, 1, 0, 1) end
    local panel = type(shape) == "table" and shape
    if not panel and shape >= 3 then
        if previous == 2 then Skin.ShapeOwnedTexture(texture, nil) end
        texture:SetTexture(shape == 5 and MEDALLION or BAR_END)
        if shape == 4 then texture:SetTexCoord(1, 0, 0, 1) end
        texture:SetVertexColor(r, g, b, alpha)
        return shape
    end
    if Skin.PaintPanelFill(texture, panel or shape == 2, previous, r, g, b, alpha) then return 2 end
end

-- shape: the geometry the window paints with (GetWindowShape); nil follows
-- the skinned windows.
function Skin.SetOwnedWindowContour(frame, inset, shape)
    if roundedContours[frame] == inset and contourShapes[frame] == shape then return end
    roundedContours[frame], contourShapes[frame] = inset, shape
    local engine = LoadedEngine()
    local focus = engine and engine.WindowFocus
    if focus and focus.OwnedContourChanged then focus.OwnedContourChanged(frame) end
end

function Skin.GetOwnedWindowContour(frame)
    local inset = roundedContours[frame]
    if inset ~= nil then return contourShapes[frame] or Skin.GetRoundedWindowGeometry(), inset end
end

local function NewRoundedMask(engine, owner)
    local safety = engine.Safety
    if not safety.CanCreateRegions(owner, not Suite.IsCombatLocked()) or not safety.HasMethod(owner, "CreateMaskTexture") then return end
    local mask = owner:CreateMaskTexture()
    if not safety.HasMethod(mask, "ClearTextureSlice") or not safety.HasMethod(mask, "SetTextureSliceMargins")
        or not safety.HasMethod(mask, "SetTextureSliceMode") then
        mask:Hide()
        return
    end
    mask:SetAllPoints(owner)
    return mask
end

-- All supplied regions belong to the Suite. Their normal material painters
-- keep ownership of gradients, tints and visibility while this clips the art.
function Skin.MaskOwnedWindow(owner, state, geometry, ...)
    if not geometry then
        if state and state.active then
            for region in pairs(state.regions) do
                region:RemoveMaskTexture(state.mask)
                state.regions[region] = nil
            end
            state.mask:Hide()
            state.active = nil
        end
        return state
    end
    local engine = LoadedEngine()
    if not engine then return state end
    if not state then
        local mask = NewRoundedMask(engine, owner)
        if not mask then return end
        state = { mask = mask, regions = {} }
    end
    engine.Geometry.ConfigureShape(state.mask, geometry.fill, geometry)
    if not state.active then
        state.mask:Show()
        state.active = true
    end
    for i = 1, select("#", ...) do
        local region = select(i, ...)
        if region and not state.regions[region] then
            region:AddMaskTexture(state.mask)
            state.regions[region] = true
        end
    end
    return state
end

function Skin.PaintRoundedWindowShadow(texture, geometry, opacity, alwaysApply)
    local engine = LoadedEngine()
    if not engine then return end
    engine.Geometry.ConfigureShape(texture, geometry.fill, geometry, alwaysApply)
    texture:SetVertexColor(0, 0, 0, opacity)
end

-- shape: the geometry the window paints with (GetWindowShape); nil follows
-- the skinned windows.
function Skin.PaintRoundedWindowOutline(frame, art, pixels, r, g, b, a, strata, level, attachToWindow, logicalWidth, shape)
    if pixels <= 0 then
        if art then art:Hide() end
        return art
    end
    local engine = LoadedEngine()
    if engine and engine.WindowFocusVisual then
        local visual = engine.WindowFocusVisual
        return visual.PaintRoundOutline(frame, art, pixels, r, g, b, a, strata, level, attachToWindow, logicalWidth, shape)
    end
    return art
end

function Skin.GetTooltipBorder()
    local engine = LoadedEngine()
    local tooltips = Suite.Tooltips
    local chrome = tooltips and tooltips.TooltipChrome or engine and engine.TooltipChrome
    if not chrome then return nil end
    EnsureAppearanceHook(engine)
    if tooltips then
        if not tooltips.DB.enabled then return nil end
    elseif not Skin.WindowsEnabled() then return nil end
    local r, g, b, a = chrome.GetBorder()
    if not (Suite.Finite(r) and Suite.Finite(g) and Suite.Finite(b) and Suite.Finite(a)) then return nil end
    if not tooltipBorder or tooltipBorder[1] ~= r or tooltipBorder[2] ~= g or tooltipBorder[3] ~= b or tooltipBorder[4] ~= a then
        tooltipBorder = { r, g, b, a }
    end
    return tooltipBorder
end

function Skin.Acquire(moduleID)
    if not Skin.enabled or type(moduleID) ~= "string" or not moduleID:match("^[%a][%w_]*$") then
        return nil
    end
    if not clients[moduleID] and not Skin.EnsureEngine() then return nil end
    if not Skin.WindowsEnabled() then return nil end
    if clients[moduleID] then return clients[moduleID] end
    local api = _G.MapkoSkin.GetAPI(2, 0)
    if not api or type(api.RegisterAddon) ~= "function" then return nil end
    HookOwnedAppearance(api)
    local engine, client = LoadedEngine()
    if engine and engine.PublicAPI and engine.PublicAPI.RegisterSuiteAddon then
        client = engine.PublicAPI.RegisterSuiteAddon(moduleID)
    else client = api:RegisterAddon("MSUF_Suite_" .. moduleID) end
    if client then clients[moduleID] = client end
    return client
end

-- The character window shares the embedded skin's item audit, even when its
-- visual skin is disabled. Keep the engine's normal load/migration boundary.
function Skin.GetEquipmentReader()
    if not Skin.EquipmentReader and not Skin.EnsureEngine() then return nil end
    return Skin.EquipmentReader
end

function Skin.GetCharacterView()
    local provider = LoadedEngine()
    local details = provider and provider.CharacterDetails
    return details and details.GetView() or "modern"
end

function Skin.GetOverrideFont()
    local provider = LoadedEngine()
    local db = provider and provider.DB
    if not (Suite.Client.isForever and db and db.enabled and db.typography.enabled) then return nil end
    local typography = provider.Typography
    return typography.GetSelectionPath(typography.GetSelection())
end

-- Explicitly authored menu roots can be registered before the optional
-- engine loads. The factory calls this again on show or after rendering.
function Skin.RegisterMenu(frame, moduleID, contentOnly)
    local client = Skin.Acquire(moduleID or "menuContent")
    if client and client.RegisterMenu then return client:RegisterMenu(frame, contentOnly) end
    return false
end

function Skin.AnimateContent(frame, token, moduleID)
    local client = Skin.Acquire(moduleID or "menuContent")
    if client and client.AnimateContent then return client:AnimateContent(frame, token) end
    return false
end

-- The client stays cached: ReleaseAll drops its targets but the skin keeps
-- the name registered, so the module's next Acquire reuses this client.
function Skin.Release(moduleID)
    local client = clients[moduleID]
    if client then client:ReleaseAll() end
end

-- Re-applies the started modules so they pick up or drop the skin. A caller
-- that applies them itself right after (undo) passes deferApply.
function Skin.SetEnabled(enabled, deferApply)
    if Suite.IsCombatLocked() then return false, "combat" end
    enabled = enabled == true
    if enabled then Skin.EnsureEngine() end
    if not enabled then
        for moduleID in pairs(clients) do Skin.Release(moduleID) end
    end
    Skin.enabled = enabled
    if Suite.RootDB then Suite.RootDB.skinEnabled = enabled end
    if enabled then Skin.NoticeWindowSkinConflicts() end
    if not deferApply and Suite.Suite.started then Suite.Suite.ApplyAll() end
    return true
end

function Skin.ApplyStartupLayout()
    local engine = LoadedEngine()
    if not engine then return end
    local adapters = engine.Adapters
    if adapters and adapters.PrepareReloadWindows then Suite.Dispatch(adapters.PrepareReloadWindows) end
    if engine.EnsureLoginApplied then engine.EnsureLoginApplied() end
end

function Skin.FinishStartupLayout()
    local engine = LoadedEngine()
    local registry = engine and engine.Registry
    if registry and registry.FlushStartupLayout then registry.FlushStartupLayout() end
end

-- Names an addon in chat once; RootDB.skinConflictNotices keeps who was told.
local function TellOnce(root, name)
    local told = root.skinConflictNotices
    if not told then
        told = {}
        root.skinConflictNotices = told
    end
    if told[name] then return end
    told[name] = true
    Suite.Print(Suite.Text("%s also restyles Blizzard's windows and may clash with the MSUF skin. To pick one, turn off"
        .. " \"Skin Blizzard windows\" on MSUF's Skinning page or %s in the AddOn list; MSUF changes nothing by itself."):format(name, name))
end

function Skin.ListWindowSkinConflicts()
    local conflicts = {}
    local provider = LoadedEngine()
    if not (provider and provider.DB and provider.DB.enabled and provider.DB.blizzardWindowsEnabled ~= false) then
        return conflicts
    end
    for _, name in ipairs(WINDOW_SKIN_ADDONS) do
        if Suite.Client.IsAddOnLoaded(name) then conflicts[#conflicts + 1] = name end
    end
    return conflicts
end

-- While the skin styles Blizzard's windows, each loaded addon that restyles
-- them too is named once. The notice only informs: neither the skin nor the
-- other addon is ever switched off for the player.
function Skin.NoticeWindowSkinConflicts()
    local root, provider = Suite.RootDB, LoadedEngine()
    if not (root and provider and type(provider.DB) == "table" and provider.DB.enabled == true
        and provider.DB.blizzardWindowsEnabled ~= false) then return end
    for _, name in ipairs(WINDOW_SKIN_ADDONS) do
        if Suite.Client.IsAddOnLoaded(name) then TellOnce(root, name) end
    end
end

-- A module that replaces a Blizzard surface starts ("before") or stopped
-- ("after"); see S.OwnsBlizzardSurface. The engine rebuilds only surfaces that
-- changed hands.
function Skin.SurfacesChanged(phase, surface, dependent)
    local provider = LoadedEngine()
    if not provider then return end
    local ownership = provider.SuiteOwnership
    if type(ownership) == "table" and type(ownership.Refresh) == "function" then ownership.Refresh(phase, surface, dependent) end
end

-- Colors the border the skin draws on a Blizzard frame (a tooltip); false
-- when the skin draws none there, so the caller colors Blizzard's own border.
-- Without a color the skin's theme border is back.
function Skin.TintEdge(frame, r, g, b)
    local provider = LoadedEngine()
    return provider ~= nil and provider.Surface.TintEdge(frame, r, g, b) == true
end

------------------------------------------------------------------ chat colours
-- The skin themes a few chat message colours with ChangeChatColor, a
-- persistent client setting of the character (its chat cache). A colour
-- equal to a theme colour proves nothing: the player may have picked it. So
-- ownership comes only from provenance (a write the skin made), never from
-- colour equality. Per category:
--
--   Session (the skin's chat adapter, MSUF_Suite_Skin/Adapters/ChatFrames.lua)
--     A change is measured against the colour the category showed before
--     the edit began, and an edit that ends where it started is no change.
--     Colours compare as the chat cache stores them, one byte per channel:
--     different stored bytes are a change, however close.
--     - a ChangeChatColor the skin did not make that leaves the stored
--       bytes as they were is a no-op: the state stays;
--     - while ColorPickerFrame is shown (one picker session: Blizzard's
--       live preview, Cancel, OK) such writes are tentative and judged only
--       when it hides, against the colour each category showed when it
--       opened: equal (Cancel, or the same colour picked again) and the
--       state stays, different and it is a change. Theme repaints wait for
--       the session's end, so the colour Cancel returns to stays the
--       skin's;
--     - a session still open at logout or disable is unfinished: each
--       category keeps the state it had when the picker opened, so an owned
--       one is restored. What a disable put back stays owed until the
--       picker closes: if Cancel brings the skin's colour back, the
--       original goes back again, with no owner left.
--     Blizzard's default is the clean profile whenever the skin starts (a
--     login, or enabling it in a session that had not loaded it): it cannot
--     tell a player who picked exactly that colour from one who never
--     changed it, as it does not watch sessions it is not loaded in.
--     unowned   -> owned     first apply, the category shows Blizzard's
--                            default and nobody changed it this session;
--                            the skin's own ChangeChatColor writes the theme
--     unowned   -> released  first apply with any other colour, or a
--                            change earlier this session
--     owned     -> released  any change the skin did not make (another
--                            colour by ChangeChatColor or a picker session,
--                            or a colour that is not the skin's at a
--                            refresh); permanent this session, no colour
--                            equality brings it back
--     owned     -> (gone)    logout or disable writes the original back
--     owned     -> recorded  that write failed: a leftover for the ledger
--     released  -            never written by the skin, never recorded
--   Ledger (here, per character, in the Suite's saved variables)
--     recorded  -> ambiguous the next session starts (SettleChatColors)
--     ambiguous -            kept; never applied on its own; a later
--                            logout neither removes nor replaces it
--     recorded/ambiguous -> (gone)  "Restore chat colors" wrote it back
--   "Restore chat colors" (Skinning page, Maintenance): a category the
--   ledger records gets its recorded original back; one that shows the
--   skin's theme colour now gets Blizzard's default (the theme colour is
--   known while the skin engine is loaded); every other category keeps the
--   player's colour. This explicit action is the one place where a colour
--   equal to the skin's counts as the skin's, and the question before it
--   names every category it changes. Its writes are external to the
--   adapter, so a category it changed is released for the session and its
--   pending leftover dropped; an entry whose write failed stays.
--
--   suiteCharacters[guid].skinChatColors = { colors = { [chatType] =
--       { original = rgb, left = rgb, ambiguous = true|nil } } }
-- Limit: a session that ends without PLAYER_LOGOUT (a crash) saves nothing,
-- so a theme colour it left in the chat cache stays until the player picks
-- another colour or uses "Restore chat colors".
local CHAT_LEDGER = "skinChatColors"
-- Blizzard's clean-profile colours of the categories the skin themes
-- (Retail's ChatTypeInfo defaults).
Skin.CHAT_COLOR_DEFAULTS = {
    SYSTEM = { 1, 1, 0 },
    MONSTER_SAY = { 1, 1, 159 / 255 },
    MONSTER_PARTY = { 170 / 255, 170 / 255, 1 },
}

-- The character's ledger entries and the owner table; nil while the
-- database or the GUID is unreadable, or while there is none.
local function ChatLedger()
    local characters = type(Suite.RootDB) == "table" and Suite.RootDB.suiteCharacters
    local guid = Suite.PublicText(UnitGUID("player"))
    local own = type(characters) == "table" and guid and characters[guid]
    local ledger = type(own) == "table" and own[CHAT_LEDGER]
    if type(ledger) ~= "table" or type(ledger.colors) ~= "table" then return nil end
    return ledger.colors, own
end

local function ReadableColor(color)
    return type(color) == "table" and Suite.Finite(color[1]) and Suite.Finite(color[2])
        and Suite.Finite(color[3])
end

local function Copy3(color)
    return { color[1], color[2], color[3] }
end

local function DropEmpty(colors, own)
    if own and next(colors) == nil then own[CHAT_LEDGER] = nil end
end

-- PLAYER_ENTERING_WORLD of the login (Startup.lua): every entry an earlier
-- session left becomes ambiguous. Never writes a colour. Returns the number
-- of entries waiting for "Restore chat colors".
function Skin.SettleChatColors()
    local colors, own = ChatLedger()
    if not colors then return 0 end
    local count = 0
    for chatType, entry in pairs(colors) do
        if type(entry) == "table" and ReadableColor(entry.original) then
            entry.ambiguous = true
            count = count + 1
        else
            colors[chatType] = nil
        end
    end
    DropEmpty(colors, own)
    return count
end

-- The skin's PLAYER_LOGOUT, after its restore. leftovers: { [chatType] =
-- { original = rgb, left = rgb } } it could not put back; each is recorded
-- unless the category already has an entry (the earlier original stays).
-- Nothing is removed here: only "Restore chat colors" consumes entries.
function Skin.CloseChatColors(leftovers)
    local colors = ChatLedger()
    for chatType, entry in pairs(leftovers or {}) do
        if type(chatType) == "string" and ReadableColor(entry.original) and ReadableColor(entry.left)
            and not (colors and colors[chatType]) then
            if not colors then
                local ledger = Suite.CharacterData(CHAT_LEDGER)
                if not ledger then return end
                ledger.colors = {}
                colors = ChatLedger()
            end
            colors[chatType] = { original = Copy3(entry.original), left = Copy3(entry.left) }
        end
    end
end

-- The number of recorded colours "Restore chat colors" would put back.
function Skin.PendingChatColors()
    local colors = ChatLedger()
    local count = 0
    for _ in pairs(colors or {}) do count = count + 1 end
    return count
end

-- The colour the skin themes a category with now, one byte per channel, as
-- the chat cache stores it. Only the loaded skin engine knows it (its theme
-- decides it); nil without it. The engine ships with this Suite.
local function SkinThemeColor(chatType)
    local provider = LoadedEngine()
    local chat = provider and provider.ChatFramesSkin
    return chat and chat.ThemeMessageColor(chatType) or nil
end

local function StoredByte(value) return math.floor(value * 255 + 0.5) end

-- True when the category's colour now is the skin's theme colour.
local function ShowsSkinColor(chatType)
    local theme = SkinThemeColor(chatType)
    local info = ChatTypeInfo[chatType]
    if not ReadableColor(theme) or type(info) ~= "table" then return false end
    -- Suite.Finite (ReadableColor) tests the secret flag before it compares.
    local current = { info.r, info.g, info.b }
    if not ReadableColor(current) then return false end
    for channel = 1, 3 do
        if StoredByte(current[channel]) ~= StoredByte(theme[channel]) then return false end
    end
    return true
end

-- What "Restore chat colors" writes, in a fixed order: a category the
-- ledger records gets its recorded original; one that shows the skin's
-- theme colour now gets Blizzard's default. Every other category keeps the
-- player's colour. This explicit action is the one place where a colour
-- equal to the skin's counts as the skin's. Returns a list of
-- { chatType = , color = rgb, recorded = true|nil }.
local CHAT_TYPES = { "SYSTEM", "MONSTER_SAY", "MONSTER_PARTY" }
function Skin.GetNativeSystemChatColor()
    local engine = LoadedEngine()
    if engine and engine.DB then return engine.DB.theme.nativeSystemChatColor == true end
end

function Skin.SetNativeSystemChatColor(value)
    local engine = LoadedEngine()
    if not (engine and engine.DB and engine.Theme) then return false end
    return engine.Theme.SetAppearance("nativeSystemChatColor", value)
end

function Skin.ChatColorRestorePlan()
    local colors = ChatLedger()
    local plan = {}
    for _, chatType in ipairs(CHAT_TYPES) do
        local entry = colors and colors[chatType]
        if type(entry) == "table" and ReadableColor(entry.original) then
            plan[#plan + 1] = { chatType = chatType, color = entry.original, recorded = true }
        elseif ShowsSkinColor(chatType) then
            plan[#plan + 1] = { chatType = chatType, color = Skin.CHAT_COLOR_DEFAULTS[chatType] }
        end
    end
    return plan
end

-- "Restore chat colors": the categories of the plan above get their colour.
-- asked (optional { [chatType] = true }): the categories the player was
-- shown; a category outside it is left alone, so Yes never changes more than
-- the question said. A written entry goes; an entry whose write failed
-- stays. Refused in combat. Returns ok (every write went through), the
-- number written and the number that failed; or false, "combat".
function Skin.RestoreChatColors(asked)
    if Suite.IsCombatLocked() then return false, "combat" end
    local colors, own = ChatLedger()
    local written, failed = 0, 0
    for _, step in ipairs(Skin.ChatColorRestorePlan()) do
        local chatType, color = step.chatType, step.color
        if not asked or asked[chatType] then
            if Suite.Dispatch(Suite.Finish, ChangeChatColor, chatType, color[1], color[2], color[3]) then
                written = written + 1
                if colors then colors[chatType] = nil end
            else
                failed = failed + 1
            end
        end
    end
    if colors then DropEmpty(colors, own) end
    return failed == 0, written, failed
end

function Skin.OpenEditor(parent, width, height)
    if Suite.IsCombatLocked() then return false, "combat" end
    Skin.EnsureEngine()
    local provider = _G.MapkoSkin
    if type(provider) ~= "table" or type(provider.MountOptions) ~= "function" then
        return false, "skin-editor-unavailable"
    end
    return provider.MountOptions(parent, width, height)
end
