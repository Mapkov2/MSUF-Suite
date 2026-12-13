local _, P = ...
-- Basics / All settings, the menu style the Nameplates page set: a page shows
-- the basics of what is selected and keeps its other sections hidden until
-- the user asks for every option. The choice is kept with the menu's state.
-- A search hit or a settings jump shows every section for this visit;
-- leaving the page or closing the menu ends the visit.
--
-- A page's table (`ui`) carries the view: ui.revealAll is the visit's
-- reveal, ui.view the page's options (View.Attach).
local Tr, HM = P.Tr, P.HM
local View = {}
P.BasicsView = View

-- opts: state (the menu state's name), apply(ui) (shows and hides the
-- sections), texts = { basics, all } for the line that switches,
-- available(ui) (optional: false shows everything), endVisit(ui) (optional:
-- clears the page's own visit state, returns whether there was any).
function View.Attach(ui, opts)
    ui.view = opts
    return ui
end

local function State(ui)
    return P.Suite.HostBridge.GetPersistentMenuState(P.M, ui.view.state)
end

function View.ShowsAll(ui)
    local view = ui.view
    if ui.revealAll == true or State(ui).all == true then return true end
    return view.available ~= nil and not view.available(ui)
end

-- The user's choice; Basics returns to the top of the page.
function View.SetAll(ui, all)
    State(ui).all = all == true or nil
    ui.revealAll = nil
    if ui.view.endVisit then ui.view.endVisit(ui) end
    ui.view.apply(ui)
    local scroll = not all and P.M.scrollFrame
    if scroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
end

-- Every section for this visit.
function View.Reveal(ui)
    ui.revealAll = true
    ui.view.apply(ui)
end

-- Leaving the page or closing the menu ends the visit's reveal; the page
-- returns to the user's choice the next time it shows.
function View.EndVisitOnHide(ui, wrapper)
    if not (wrapper and wrapper.HookScript) then return end
    wrapper:HookScript("OnHide", function()
        local had = ui.revealAll ~= nil
        ui.revealAll = nil
        if ui.view.endVisit and ui.view.endVisit(ui) then had = true end
        if had then ui.revealEnded = true end
    end)
    wrapper:HookScript("OnShow", function()
        if not ui.revealEnded or ui.building then return end
        ui.revealEnded = nil
        ui.view.apply(ui)
    end)
end

function View.PaintStrip(ui, strip, all)
    if not strip then return end
    local texts = ui.view.texts
    P.SetTranslatedText(strip.text, Tr(all and texts.all or texts.basics))
    P.SetButtonText(strip.button, Tr(all and "Show basics only" or "Show full list"))
    P.PreviewCanvas.FitToolbarButton(strip.button)
end

-- The line that switches between Basics and All settings: a flow entry of
-- `builder` (the page lays it out first, above the sections).
local STRIP_HEIGHT, STRIP_BUTTON = 40, 150
function View.Strip(ui, builder, pageKey, id)
    local frame = P.Suite.HostBridge.MenuFlowSection(builder, STRIP_HEIGHT, 8)
    local entry = builder.layoutEntries[#builder.layoutEntries]
    local button = P.T.Button(frame, "Show full list", STRIP_BUTTON, 24)
    button:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() View.SetAll(ui, not View.ShowsAll(ui)) end)
    if P.M.RegisterControlMetadata then
        P.M.RegisterControlMetadata(button, P.Meta(pageKey, id, "view.allSettings", "ephemeral"), "Show full list", "button")
    end
    local text = P.T.Font(frame, "GameFontHighlightSmall", "", P.T.colors.muted)
    text:SetPoint("LEFT", frame, "LEFT", 16, 0)
    text:SetPoint("RIGHT", button, "LEFT", -12, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetMaxLines(2)
    local strip = { frame = frame, entry = entry, button = button, text = text }
    View.PaintStrip(ui, strip, View.ShowsAll(ui))
    return strip
end

-- A module's rules for `keys`, in that order: the ones this client offers
-- (getControls) and the menu shows.
function View.Rules(id, keys)
    local spec = P.catalog[id]
    local offered = {}
    for _, rule in ipairs(spec.getControls and spec.getControls(P.S.Config(id)) or spec.controls) do
        offered[rule.key] = rule
    end
    local rules = {}
    for _, key in ipairs(keys) do
        local rule = offered[key]
        if rule and not rule.hidden and not rule.previewOnly then rules[#rules + 1] = rule end
    end
    return rules
end

-- A basics row edits its setting through the same getter, setter, gate and
-- undo as the section's row, without a search identity of its own: search
-- and exact jumps keep leading to the section.
local IDENTITY = { controlId = true, identityKey = true, controlPath = true, classification = true,
    settingKey = true, sectionId = true, historyMode = true, pageKey = true }

-- The rows without that identity, as new tables (a page's own rows qualify).
function View.Anonymous(rows)
    for index, row in ipairs(rows) do
        local copy = { catalog = false }
        for field, value in pairs(row) do
            if not IDENTITY[field] then copy[field] = value end
        end
        rows[index] = copy
    end
    return rows
end

function View.Rows(pageKey, id, rules, keyFn)
    local built = P.RuleRows(pageKey, id, rules, keyFn)
    View.Anonymous(built.rows)
    built.anonymousStrings = true
    return built
end

-- The basics grid; its controls are part of `owner` for search. opts:
-- columns, editWhileOff, keyFn (maps a template key to the live one, for a
-- page whose rows follow a selected window or bar). Returns the next free y
-- and the widgets.
function View.Grid(ctx, parent, pageKey, id, rules, y, width, owner, opts)
    opts = opts or {}
    local bottom, entries = P.RuleGrid(ctx, parent, pageKey, id, rules, y, width, opts.keyFn, nil, opts.columns,
        View.Rows(pageKey, id, rules, opts.keyFn), opts.editWhileOff)
    local widgets = {}
    for _, entry in ipairs(entries) do
        if entry.widget then
            entry.widget._msufSuiteKey = entry.rule and entry.rule.key or nil
            widgets[#widgets + 1] = entry.widget
            HM.ExcludeFromSearch(entry.widget, owner)
        end
    end
    return bottom, widgets
end
