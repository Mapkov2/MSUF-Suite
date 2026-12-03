local _, P = ...
local W, Tr, HM = P.W, P.Tr, P.HM

function P.SkinColorTarget(skin, row)
    local getEpoch = skin.Database and skin.Database.GetHistoryEpoch or P.ColorHistoryEpoch
    local profile, epoch = skin.DB, getEpoch()
    local r, g, b, a = row.get()
    local function Current()
        return skin.DB == profile and getEpoch() == epoch and not P.Combat()
    end
    local function Get()
        if Current() then return row.get() end
        return r, g, b, a
    end
    return { label = row.label, get = Get,
        set = function(...)
            if Current() then return row.set(...) end
            return false
        end,
        settingKey = row.settingKey, hasOpacity = true,
        getOpacity = function() return select(4, Get()) end }
end

function P.AttachSkinColors(body, title, rows, getEngine)
    getEngine = getEngine or P.SkinPageKit.Engine
    local colorRows = {}
    for _, row in ipairs(rows) do
        if row.kind == "color" then colorRows[#colorRows + 1] = row end
    end
    if #colorRows == 0 or not W.AttachContextColorShortcut then return end
    local shortcut = W.AttachContextColorShortcut(body, {
        title = Tr(title),
        maxTargets = #colorRows,
        getTargets = function()
            local targets, engine = {}, getEngine()
            if not engine then return targets end
            for _, row in ipairs(colorRows) do
                targets[#targets + 1] = P.SkinColorTarget(engine, row)
            end
            return targets
        end,
    })
    if shortcut then
        HM.ReleaseColorShortcut(shortcut)
        for _, row in ipairs(colorRows) do
            if P.Suite.HostBridge.ConsiderOutlineColorShortcut(shortcut, row.settingKey, row.searchLabel or row.label, function()
                local engine = getEngine()
                return engine and P.SkinColorTarget(engine, row)
            end) then break end
        end
    end
end

function P.LayoutColorRows(parent, controls, rows, y, width, columns)
    local gap, left = 18, 16
    local cell = math.floor((width - gap * (columns - 1)) / columns)
    local height = 34
    for i, row in ipairs(rows) do
        local column = (i - 1) % columns
        local widget = controls[row.id]
        local label = widget and HM.GetControlTitle(widget)
        if label then
            local x = left + column * (cell + gap)
            label:SetWidth(math.max(36, cell - widget:GetWidth() - 12))
            label:SetJustifyH("LEFT")
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
            widget:ClearAllPoints()
            widget:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + cell, y + 2)
            height = math.max(height, math.ceil(label:GetStringHeight() or 0))
        end
        if column == columns - 1 or i == #rows then
            y = y - height - 6
            height = 34
        end
    end
    return y
end

------------------------------------------------------------------ MSUF Colors > Suite
-- A module whose editor owns its colors (pattern v2: each part's colors behind MSUF's ::: in its
-- inspector header) keeps its old section on MSUF's Colors page with a note and the way there
-- instead of a second copy of its color rows: one control per color, and search finds each color
-- once, in its editor. Skinning's palette ("Suite skin", colors_suite_skin) is one of them.
local function PageTitle(pageKey)
    for _, page in ipairs(P.pages) do
        if page.key == pageKey then return page.title end
    end
    return pageKey
end

-- "Edit in <page>": the page, the first part (parts-list order, every scope) whose ::: holds colors,
-- that shortcut flashing; a module without one opens on its global part.
local function EditIn(id)
    if P.Combat() then return false end
    local mod = P.EditorShell.Ensure(P.EditorRegistry.Module(id))
    local ui = mod.nav.Ui(true)
    if not (ui and ui.inspector) then return false end
    for _, scope in ipairs(mod.registry.Scopes()) do
        for _, part in ipairs(mod.registry.PartsFor(scope)) do
            if P.EditorChips.Offer(mod, ui.inspector, part, scope).colors then
                mod.nav.SelectPart(part.key, { kind = scope })
                return P.EditorChips.Flash(ui.inspector, "colors")
            end
        end
    end
    return mod.nav.SelectPart(nil)
end

-- reset: the section's Reset (its "..."), as the color section had it.
function P.EditorColorsNote(ctx, b, id, sectionId, title, reset)
    local page = PageTitle(P.EditorRegistry.Module(id).page)
    title = Tr(title or P.catalog[id].title)
    -- The button's search identity keeps the old notes' ids (action.editInChat, action.editInDamageMeter).
    local action = "action.editIn" .. page:gsub("(%a)(%w*)", function(first, rest) return first:upper() .. rest end):gsub("%s", "")
    P.LazySection(b, sectionId, title, false, {
        content = function(body)
            local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
            local note = P.Text(body, "", 16, -18, width)
            P.SetTranslatedText(note,
                Tr("These colors are with their parts on the %s page: select a part, then the three dots (:::) in its header.")
                    :format(Tr(page)))
            local y = -18 - math.max(14, math.ceil(note:GetStringHeight() or 14)) - 14
            local button = P.Button(ctx, body, "", 16, y, math.min(width, 240), function() EditIn(id) end, nil,
                P.Meta("colors", id, action, "action", sectionId))
            P.SetButtonText(button, Tr("Edit in %s"):format(Tr(page)))
            return y - 40
        end,
        shell = reset and function(section) P.AttachSectionReset(ctx, section, title, reset) end,
        finish = function(section, y) P.FinishBody(b, section, y) end,
    })
end

-- The Skin palette's reset: the engine loads on demand (never in combat); one undo step.
local function ResetSkinColors()
    local Kit = P.SkinPageKit
    local skin = Kit.Engine()
    if not skin then return false end
    return Kit.Change(skin, "Reset Suite skin colors", "colors.reset", function()
        skin.Theme.ResetColors()
        return true
    end)
end

-- MSUF Colors > Suite skin: the palette is edited in the Skinning editor; its reset stays here.
function P.BuildSkinColors(ctx, b)
    return P.EditorColorsNote(ctx, b, "skinning", "colors_suite_skin", "Suite skin", ResetSkinColors)
end
