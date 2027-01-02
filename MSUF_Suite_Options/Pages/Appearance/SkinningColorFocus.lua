local _, P = ...
-- Follow the role the painter used, never a coincidence of RGB values.
-- Only this editor owns the markers. No writes or anchors on native frames.
local Focus = {}
P.SkinColorFocus = Focus
local Suite, floor, min, max = P.Suite, math.floor, math.min, math.max
local marks, used, driver, active = {}, 0
-- The older host signals picker close only through the Finish callback.
local PickerOpen = P.W.IsColorContextPickerOpen or function() return true end
local sides = { "TOP", "BOTTOM", "LEFT", "RIGHT" }

local function Stroke(frame, size, pad, r, g, b)
    for i, side in ipairs(sides) do
        local line = frame:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(r, g, b, 1)
        if i <= 2 then
            local y = i == 1 and pad or -pad
            line:SetPoint(side .. "LEFT", frame, side .. "LEFT", -pad, y)
            line:SetPoint(side .. "RIGHT", frame, side .. "RIGHT", pad, y)
            line:SetHeight(size)
        else
            local x = i == 3 and -pad or pad
            line:SetPoint("TOP" .. side, frame, "TOP" .. side, x, pad)
            line:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. side, x, -pad)
            line:SetWidth(size)
        end
    end
end

local function NewMark()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:EnableMouse(false)
    frame.tint = frame:CreateTexture(nil, "BACKGROUND")
    frame.tint:SetAllPoints()
    frame.tint:SetColorTexture(.20, 1, .86, .18)
    Stroke(frame, 4, 3, .01, .04, .06)
    Stroke(frame, 2, 2, .30, 1, .85)
    marks[#marks + 1] = frame
    return frame
end

local function Trim()
    for i = used + 1, #marks do
        if not marks[i]:IsShown() then break end
        marks[i]:Hide()
    end
end

-- GetRect may return nothing or secret coordinates. Clip to scroll parents
-- before copying the screen rectangle onto an independent, mouse-free frame.
local function Rect(safe, region, text)
    local x, y, w, h = safe.Call(region, "GetRect")
    if not Suite.Finite(x) or not Suite.Finite(y) or not Suite.Finite(w) or not Suite.Finite(h) then return end
    local scale = safe.Read(region, "GetEffectiveScale")
    if not Suite.Finite(scale) or scale <= 0 or w <= 0 or h <= 0 then return end
    if text then
        local width = safe.Read(region, "GetStringWidth")
        if width == 0 then return end
        local align = safe.Read(region, "GetJustifyH")
        if Suite.Finite(width) and width > 0 and width < w and align then
            if align == "RIGHT" then x = x + w - width
            elseif align == "CENTER" then x = x + (w - width) / 2 end
            w = width
        end
    end
    scale = scale / UIParent:GetEffectiveScale()
    return x * scale, y * scale, (x + w) * scale, (y + h) * scale
end

local function Mark(region, kind)
    local safe = active.skin.Safety
    if not safe.CanAccessFrame(region) or not safe.Read(region, "IsVisible") or safe.Read(region, "GetAlpha") == 0 then return end
    local objectType = safe.Read(region, "GetObjectType")
    local left, bottom, right, top = Rect(safe, region, objectType == "FontString")
    if not left then return end
    -- Layered regions render with their parent. A default MEDIUM/0 on
    -- the region itself would put the marker behind a DIALOG window.
    local owner = region
    if objectType == "FontString" or objectType == "Texture" or objectType == "MaskTexture"
        or objectType == "Line" or not safe.Read(region, "GetFrameStrata") then
        owner = safe.Read(region, "GetParent")
    end
    if not safe.CanAccessFrame(owner) then return end
    local strata, level = safe.Read(owner, "GetFrameStrata"), safe.Read(owner, "GetFrameLevel")
    if not strata or not Suite.Finite(level) or safe.Read(owner, "GetEffectiveAlpha") == 0 then return end
    local parent = owner ~= region and owner or safe.Read(owner, "GetParent")
    for _ = 1, 16 do
        if not parent or parent == UIParent then break end
        if not safe.CanAccessFrame(parent) then return end
        if safe.Read(parent, "DoesClipChildren") then
            local x, y, r, t = Rect(safe, parent)
            if not x then return end
            left, bottom, right, top = max(x, left), max(y, bottom), min(r, right), min(t, top)
        end
        parent = safe.Read(parent, "GetParent")
    end
    if right <= left or top <= bottom or left >= UIParent:GetWidth() or bottom >= UIParent:GetHeight()
        or top <= 0 or right <= 0 then return end
    if kind == "fill" then
        local gap = min(3, (top - bottom) / 5, (right - left) / 5)
        left, bottom, right, top = left + gap, bottom + gap, right - gap, top - gap
    end
    used = used + 1
    local frame = marks[used] or NewMark()
    local x, y, w, h = floor(left), floor(bottom), max(3, floor(right - left)), max(3, floor(top - bottom))
    if frame.stratum ~= strata or frame.level ~= level then
        frame:SetFrameStrata(strata)
        frame:SetFrameLevel(min(65535, level + 2))
        frame.stratum, frame.level = strata, level
    end
    if frame.x ~= x or frame.y ~= y or frame.w ~= w or frame.h ~= h then
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
        frame:SetSize(w, h)
        frame.x, frame.y, frame.w, frame.h = x, y, w, h
    end
    frame.tint:SetShown(kind == "fill" or kind == "text")
    frame:Show()
end

local function Surface(skin, state, key)
    if not state or state.visible == false or not state.spec then return end
    local spec = state.spec
    local material = skin.Theme.GetMaterial(state.active and spec.activeRole or spec.role or "panel")
    local edge = skin.Surface.GetEdgePaint(state, material)
    local theme = skin.DB.theme
    local gradient = theme.gradient == true and (theme.gradientStrength or 1) > 0
    local fillKey = spec.appearanceToken == "dropdown" and theme.dropdownColorSource or spec.appearanceToken
    if edge == key then
        Mark(state.edge, "edge")
    elseif key == fillKey or key == "hover" and (state.highlight or state.hoverOverlay)
        or key == "pressed" and state.pushed then
        Mark(state.target, "fill")
    elseif not spec.resolveFill and (key == material.from or gradient and key == material.to) then
        Mark(state.fill, "fill")
    end
    if key == "background" and state.depth then Mark(state.depth) end
    if key == "ink" and state.disabled and skin.Safety.Read(state.target, "IsEnabled") == false then Mark(state.disabled, "fill") end
end

local function GlyphUses(skin, kind, key)
    local role = skin.WindowActionSkin.ColorRole
    return key == role(kind, "normal") or key == role(kind, "pushed")
        or key == role(kind, "highlight") or key == role(kind, "disabled")
end

local function TextAndIcons(skin, key)
    if key == "text" or key == "blizzardYellow" or key == "title" or key == "disabled" then
        skin.BlizzardYellow.VisitColor(key, Mark)
    end
    if key == "text" then
        skin.GameMenuSkin.VisitLabels(Mark)
        skin.WorldMapQuests.VisitText(Mark)
    end
    skin.CharacterStats.VisitColor(key, Mark)
    for _, parts in pairs(skin.CharacterPanel.tabParts) do
        if parts.token == key then Mark(parts.label, "text") end
        if key == "accent" then Mark(parts.rule) end
    end
    for _, owner in pairs(skin.ChatFramesSkin.owners) do
        for region, state in pairs(owner.textStates) do
            if state.role == key then Mark(region, "text") end
        end
    end
    for region, token in pairs(skin.CharacterDetails.textRoles) do
        if key == token then Mark(region, "text") end
    end
    for region, record in pairs(skin.QuestText.colors) do
        if record.role == key then Mark(region, "text") end
    end
    for _, owner in pairs(skin.AddonSkinVisuals.owners) do
        for region, record in pairs(owner.textColors) do
            if record.role == key then Mark(region, "text") end
        end
        for region, record in pairs(owner.tints) do
            if record.role == key then Mark(region) end
        end
    end
    skin.PublicWidgets.VisitColor(key, Mark)
end

local function Widgets(skin, key)
    TextAndIcons(skin, key)
    local registry = skin.Registry
    local surfaces = registry.tokenConsumers[key]
    if surfaces then
        for frame in pairs(surfaces) do Surface(skin, registry.GetSurface(frame), key) end
    end
    for set in pairs(skin.AdapterKit.textColorSets) do
        for region, token in pairs(set.roles) do
            if token == key and skin.AdapterKit.textOwners[region] == set and skin.Safety.CanAccessFrame(region) then
                -- SimpleHTML paragraph and vertex adapters supply a proxy.
                local target = region
                if not skin.Safety.HasMethod(region, "GetRect") then target = Suite.Safety.Field(region, "target") end
                Mark(target, "text")
            end
        end
    end
    for region, state in pairs(skin.Checkmarks.states) do
        if state.colorRole == key then Mark(region) end
    end
    for region, state in pairs(skin.ScrollBarSkin.regionOwners) do
        local tint = state.tints[region]
        if tint and tint.role == key then Mark(region) end
    end
    local actions = skin.WindowActionSkin
    for button, state in pairs(actions.states) do
        if state.visible and state.nativeCaptured and GlyphUses(skin, state.kind, key) then Mark(button) end
    end
    if key == "iconBorder" then
        for _, state in pairs(skin.IconSkin.states) do
            if state.linesShown and state.usesThemeBorder then Mark(state.icon) end
        end
    elseif key == "windowOutline" then
        for _, state in pairs(skin.WindowFocus.records) do
            if state.outline and state.outline:IsShown() or state.roundOutline and state.roundOutline:IsShown() then
                Mark(state.frame)
            end
        end
    elseif key:match("^microIcon") then
        skin.MicroMenuSkin.VisitTintedButtons(Mark)
    end
end

-- Include the actual sample's text and glyphs. Surface-backed controls in
-- the preview already participate in the same index as Blizzard windows.
local function PreviewTargets(preview, skin, key)
    for _, row in ipairs(preview.labels) do
        if row.token == key then Mark(row.region, "text") end
    end
    for _, icon in ipairs(preview.controlIcons) do
        if icon.token == key or icon.token == "blizzardExpand" and key:match("^blizzardExpand") then Mark(icon.texture) end
    end
    for _, action in ipairs(preview.captions) do
        if action.glyph:IsShown() and GlyphUses(skin, action.kind, key) then Mark(action.cell) end
    end
    if key == "windowOutline" then Mark(preview.shell) end
    if preview.micro and key:match("^microIcon") and skin.DB.icons.microMenu.tint ~= "native" then
        for _, button in ipairs(preview.micro.buttons) do Mark(button.icon) end
    end
end

-- A live sample remains legible even for a transient state (pressed,
-- disabled, dropdown) or when its corresponding window is closed.
local shadedOnly = { blue = true, buttonFillAlt = true, microBarFillAlt = true, microButtonFillAlt = true }
local function Sample(preview, skin, key, label)
    local box = preview.colorSample
    if not box then
        box = CreateFrame("Frame", nil, preview.section)
        box:EnableMouse(false)
        box:SetHeight(26)
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.035, .049, .064, .98)
        box.strip = box:CreateTexture(nil, "ARTWORK")
        box.strip:SetPoint("TOPLEFT")
        box.strip:SetPoint("BOTTOMLEFT")
        box.strip:SetWidth(3)
        box.strip:SetColorTexture(.30, 1, .85, 1)
        box.chip = box:CreateTexture(nil, "ARTWORK")
        box.chip:SetSize(26, 16)
        box.chip:SetPoint("LEFT", 10, 0)
        box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.text:SetPoint("LEFT", 43, 0)
        box.text:SetPoint("RIGHT", -6, 0)
        box.text:SetJustifyH("LEFT")
        box.text:SetWordWrap(false)
        box:Hide()
        preview.colorSample = box
    end
    local theme = skin.DB.theme
    if shadedOnly[key] and (not theme.gradient or theme.gradientStrength == 0) then
        label = label .. "  ·  " .. P.Tr("Shaded surfaces") .. " " .. P.Tr("Off")
    end
    if box.label ~= label or box.key ~= key then
        box.key, box.label = key, label
        P.SetTranslatedText(box.text, label)
    end
    local r, g, b, a = skin.Theme.GetColor(key)
    if box.r ~= r or box.g ~= g or box.b ~= b or box.a ~= a then
        box.r, box.g, box.b, box.a = r, g, b, a
        box.chip:SetColorTexture(r, g, b, a)
    end
    if not box:IsShown() then box:Show() preview.Layout() end
end

function Focus.Position(preview, bottom)
    local sample = preview.colorSample
    if not sample:IsShown() then return bottom end
    sample:ClearAllPoints()
    sample:SetPoint("TOPLEFT", preview.section, "TOPLEFT", 16, -bottom - 6)
    sample:SetPoint("TOPRIGHT", preview.section, "TOPRIGHT", -16, -bottom - 6)
    return bottom + 32
end

local function Stop()
    if not active then return end
    local preview = active.preview
    active, used = nil, 0
    driver:Hide()
    driver:UnregisterEvent("PLAYER_REGEN_DISABLED")
    Trim()
    if preview and preview.colorSample then
        preview.colorSample:Hide()
        if preview.section:IsVisible() and not P.Combat() then preview.Layout() end
    end
end

local function Paint()
    local session = active
    if not session then return end
    if P.Combat() or not session.source:IsVisible() or session.profile ~= session.skin.DB
        or session.guard and not session.guard()
        or session.picker and not PickerOpen() then
        Stop()
        return
    end
    used = 0
    local skin, key, preview = session.skin, session.key, session.preview
    if preview and preview.section:IsVisible() then
        Sample(preview, skin, key, session.label)
        PreviewTargets(preview, skin, key)
    end
    if skin.DB.enabled ~= false then Widgets(skin, key) end
    Trim()
end

local function Start(source, skin, key, label, picker)
    if P.Combat() or not source:IsVisible() or not skin.Defaults.theme.colors[key] then return end
    if active and active.skin ~= skin then Stop() end
    if not driver then
        driver = CreateFrame("Frame", nil, UIParent)
        driver:SetScript("OnEvent", Stop)
        driver:SetScript("OnUpdate", function(self, elapsed)
            self.time = self.time + elapsed
            if self.time >= .15 or active and active.changed then
                self.time = 0
                if active then active.changed = nil end
                Paint()
            end
        end)
    end
    local mod = P.EditorRegistry.Module("skinning")
    local ui = mod and mod.nav and mod.nav.ui
    active = { source = source, skin = skin, profile = skin.DB, key = key, label = label, guard = P.ProfileGuard(),
        picker = picker, preview = ui and ui.skinPreview }
    driver.time = 0
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:Show()
    Paint()
    return active
end

-- Swatch and adjacent Class color switch share one color role.
function Focus.Bind(widget, skin, key, label)
    if not widget or not widget.HookScript then return end
    widget:HookScript("OnEnter", function()
        if not active or not active.picker then Start(widget, skin, key, label) end
    end)
    widget:HookScript("OnLeave", function()
        if active and active.source == widget and not active.picker then Stop() end
    end)
    widget:HookScript("OnHide", function()
        if active and active.source == widget then Stop() end
    end)
end

-- The context picker snapshots all owners during open. After that only
-- its selected owner supplies the opacity control, including on a selection
-- change without an edit. Observe only this picker session's local targets.
function Focus.Open(anchor, options, targets)
    local first = targets[1]
    if not first or not first.skinRole then return P.W.OpenContextColors(anchor, options, targets) end
    local session
    if #targets > 1 then
        for _, target in ipairs(targets) do
            local opacity = target.getOpacity
            if target.skinRole and opacity then
                target.getOpacity = function()
                    if session and session == active and session.key ~= target.skinRole then
                        session.key, session.label, session.changed = target.skinRole, target.label, true
                    end
                    return opacity()
                end
            end
        end
    end
    local function Finish()
        if session and active == session then Stop() end
    end
    local opened = P.W.OpenContextColors(anchor, options, targets, Finish)
    if opened then session = Start(anchor, first.skinEngine, first.skinRole, first.label, true) end
    return opened
end
