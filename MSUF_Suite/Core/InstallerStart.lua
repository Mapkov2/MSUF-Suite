local _, Suite = ...
-- The first page of the setup: which way to take, the profile a player brings along (a pasted text) and the
-- profiles this account already has. Both are shown in the live preview before anything changes.
local Start = {}
Suite.InstallerStart = Start
local Text, A = Suite.Text, Suite.InstallerAppearance
local MOON = "Interface\\AddOns\\MSUF_Suite\\Media\\SetupMoon.blp"
local NIGHT_WIDTH, NIGHT_HEIGHT = A.STAGE_WIDTH - 1, A.FOOT - A.HEAD
-- Left, top and size of each star, clear of the moon and the headline.
local STARS = { { 60, 48, 2 }, { 128, 132, 1 }, { 196, 36, 1 }, { 236, 176, 2 }, { 304, 84, 1 }, { 352, 214, 1 }, { 392, 40, 2 },
    { 428, 146, 1 }, { 88, 232, 1 }, { 168, 292, 1 }, { 286, 280, 2 }, { 470, 262, 1 }, { 744, 52, 1 }, { 764, 188, 2 },
    { 702, 316, 1 }, { 560, 342, 1 }, { 34, 336, 1 }, { 418, 330, 1 }, { 636, 28, 1 }, { 770, 372, 1 } }
-- One paste arrives as a run of characters. Emptying the box in between keeps a long profile from
-- being laid out again and again.
local PASTE_BLOCK = 256

local function BuildNight(window)
    local night = CreateFrame("Frame", nil, window)
    night:SetPoint("TOPLEFT", window, "TOPLEFT", A.RAIL, -A.HEAD)
    night:SetSize(NIGHT_WIDTH, NIGHT_HEIGHT)
    local sky = night:CreateTexture(nil, "BACKGROUND")
    sky:SetTexture("Interface\\Buttons\\WHITE8X8")
    sky:SetAllPoints(night)
    local r, g, b = A.RGB("popup")
    local tr, tg, tb = A.RGB("night")
    sky:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(tr, tg, tb, 1))
    for _, star in ipairs(STARS) do
        A.Fill(night, star[1], star[2], star[3], star[3], "soft", "BORDER"):SetAlpha(star[3] > 1 and .7 or .4)
    end
    night.moon = night:CreateTexture(nil, "ARTWORK")
    night.moon:SetTexture(MOON)
    night.moon:SetSize(196, 196)
    night.moon:SetPoint("TOPLEFT", night, "TOPLEFT", 540, -88)
    night.title = A.Text(night, 32, 40, NIGHT_HEIGHT - 148, NIGHT_WIDTH - 80, 42)
    night.text = A.Text(night, 15, 40, NIGHT_HEIGHT - 98, 560, 60, "soft")
    night:Hide()
    window.night = night
end

------------------------------------------------------------------ ways
local function Way(page, index, choose)
    local tile = A.Tile(page, A.PAD, 146 + (index - 1) * 92, A.CONTENT, 84, function(self) choose(self.way) end)
    tile.title = A.Text(tile, 17, 18, 16, A.CONTENT - 36, 22)
    tile.text = A.Text(tile, 13, 18, 42, A.CONTENT - 36, 34, "soft")
    return tile
end

-- first run: the short and the full setup; any later start: one way into the presets.
local function Ways(session)
    local ways = {}
    if session and session.modeLabels then
        local quick, full = session.modeLabels()
        ways[1] = { "quick", quick, Text("Pick a preset, its colors and a window style. Three steps.") }
        ways[2] = { "full", full, Text("Also choose modules and the UI scale, then review everything.") }
    else
        ways[1] = { "full", Text("Choose a preset"), Text("Ten complete layouts, each with a live preview.") }
    end
    ways[#ways + 1] = { "import", Text("Import a profile"), Text("Paste a profile text from a friend or a website.") }
    local names = Suite.SuiteProfiles.Names()
    if #names > 1 or names[1] and names[1] ~= Suite.HostBridge.ActiveFrameProfileName() then
        ways[#ways + 1] = { "existing", Text("Use an existing profile"), Text("Take a profile this account already has.") }
    end
    return ways
end

------------------------------------------------------------------ import
local function KindText(found)
    if found.kind == "bundle" then return Text("Complete Suite profile")
    elseif found.kind == "frames" then return Text(found.part and "Some MSUF frame settings" or "MSUF frame profile")
    elseif found.kind == "skin" then return Text("Skin settings") end
    local spec = Suite.SuiteCatalog[found.id]
    return Text("Settings of one module: %s"):format(Text(spec and spec.title or found.id))
end

local function KindDetail(found)
    local text = Text(found.kind == "bundle" and "Brings its own frames and modules."
        or found.kind == "frames" and "Your Suite modules stay as they are." or "Everything else is copied from your current profile.")
    if found.part then text = Text("What the text leaves out uses MSUF's defaults.") .. " " .. text end
    return (found.skin or found.kind == "skin") and Text("The preview does not show the skin.") .. " " .. text or text
end

-- What the preview shows of a text: its own parts, the player's for the rest.
local function Shown(found)
    local active = Suite.Database.GetProfile(Suite.Database.GetActiveProfileName())
    return found.profile or active, found.frames or Suite.HostBridge.CurrentFramePreview()
end

local function Suggested(name)
    return Suite.InstallerProfiles.NextFactoryName(name and Suite.Database.IsProfileName(name) and name
        or Text("Imported profile"), true)
end

local PHASES = { decode = "Reading profile... (%.1f s)", validate = "Checking profile... (%.1f s)",
    stage = "Preparing profile... (%.1f s)", apply = "Applying profile... (%.1f s)" }

-- The bar shows while a text is read or its profile is made. -> its caption, nil while nothing runs
local function PaintProgress(import)
    local job = import.job or import.reading
    import.track:SetShown(job ~= nil)
    import.bar:SetShown(job ~= nil)
    if not job then return end
    import.bar:SetWidth(math.max(1, A.CONTENT * job.completed / job.total))
    return Text(PHASES[job.phase or "decode"]):format(GetTime() - import.started)
end

local function Stop(import)
    import.job, import.paste, import.reading = nil, nil, nil
    import.box:SetScript("OnUpdate", nil)
end

local function Forget(import)
    import.text, import.found, import.reason, import.notice = "", nil, nil, nil
end

-- Stops what still runs: a paste coming in, a text being read, an import. None of them has changed anything yet. A text
-- that was not read to its end is gone, as nothing is known about it.
function Start.Cancel(window)
    local import = window.import
    local unread = import.paste or import.reading
    Stop(import)
    if not unread then return end
    Forget(import)
    import.box:SetText("")
end

-- One part of the text per screen frame, so a large profile never holds the game.
local function Read(window, reading)
    local import = window.import
    if import.reading ~= reading or not window:IsShown() or Suite.InCombat() then return end
    local done, found, reason = reading:Step()
    if done then
        import.reading, import.found, import.reason = nil, found, reason
        if found then import.name:SetText(Suggested(found.name)) end
        return Suite.Installer.Refresh()
    end
    import.kind:SetText(PaintProgress(import))
    C_Timer.After(0, function() Read(window, reading) end)
end

-- The whole text is kept here; the box only shows its beginning. A text the box could not take has a reason instead.
function Start.SetImport(window, text, reason)
    local import = window.import
    Stop(import)
    text = type(text) == "string" and Suite.ProfileIO.Trim(text) or ""
    import.text, import.found, import.reason, import.notice, import.started = text, nil, reason, nil, GetTime()
    if text ~= "" then import.reading, import.reason = Suite.SuiteProfiles.BeginReading(text, Suggested()) end
    import.box:SetText(#text > 240 and text:sub(1, 240) .. "..." or text)
    import.box:SetCursorPosition(0)
    import.box:ClearFocus()
    Suite.Installer.Refresh()
    local reading = import.reading
    if reading then C_Timer.After(0, function() Read(window, reading) end) end
end

local function Collect(import)
    local paste, text = import.paste, import.box:GetText()
    if Suite.IsSecret(text) or type(text) ~= "string" then return end
    paste.bytes = paste.bytes + #text
    if paste.bytes <= Suite.SuiteProfiles.maxBytes then paste[#paste + 1] = text end
    import.box:SetText("")
end

local function BuildPaste(window, page)
    local import = window.import
    local area = A.Box(page, A.PAD, 146, A.CONTENT, 92, "inset")
    area:SetClipsChildren(true)
    local box = CreateFrame("EditBox", nil, area)
    box:SetPoint("TOPLEFT", area, "TOPLEFT", 10, -8)
    box:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -10, 8)
    box:SetAutoFocus(false)
    box:SetMultiLine(true)
    box:SetFontObject("GameFontHighlightSmall")
    local hint = A.Text(area, 14, 10, 8, A.CONTENT - 20, 70, "muted")
    hint:SetText(Text(IsMacClient() and "Click here and press Cmd+V to paste." or "Click here and press Ctrl+V to paste."))
    -- A paste replaces what is there, so the whole text is selected first.
    local function SelectAll(self) self:HighlightText() end
    box:SetScript("OnEditFocusGained", SelectAll)
    box:SetScript("OnMouseUp", SelectAll)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    local function Finish(self)
        self:SetScript("OnUpdate", nil)
        Collect(import)
        local paste = import.paste
        import.paste = nil
        if paste.bytes <= Suite.SuiteProfiles.maxBytes then return Start.SetImport(window, table.concat(paste)) end
        Start.SetImport(window, "", "Suite profile is too large")
    end
    local function Begin()
        if import.paste then return end
        Stop(import)
        import.paste = { bytes = 0, count = 0 }
        box:SetScript("OnUpdate", Finish)
    end
    box:SetScript("OnChar", function()
        Begin()
        import.paste.count = import.paste.count + 1
        if import.paste.count % PASTE_BLOCK == 0 then Collect(import) end
    end)
    -- Emptying the box, or a paste the client reports without its characters, is read as well.
    box:SetScript("OnTextChanged", function(self, byPlayer)
        if byPlayer then Begin() end
        local text = self:GetText()
        hint:SetShown(not import.paste and not Suite.IsSecret(text) and text == "")
    end)
    import.box, import.hint, import.area = box, hint, area
    area:EnableMouse(true)
    area:SetScript("OnMouseDown", function() box:SetFocus() end)
end

-- The help of a choice stands where the preview explains itself, or in the night picture.
local function Explain(window, row, label, help)
    local title, text, before
    row:HookScript("OnEnter", function()
        local night = window.night:IsShown()
        title, text = night and window.night.title or window.dockTitle, night and window.night.text or window.dockText
        before = { title:GetText(), text:GetText() }
        title:SetText(Text(label))
        text:SetText(Text(help))
    end)
    row:HookScript("OnLeave", function()
        if not before then return end
        title:SetText(before[1])
        text:SetText(before[2])
        before = nil
    end)
end

-- MSUF's own help for these switches also explains the export, which the setup does not have.
local MACROS = "On: the import asks before it adds the macros in the text. Macros you already have stay."
local HELP = {
    profileIncludeBlizzardEM = "On: Blizzard's own frames move to the places in the text. Off: they stay where they are.",
    profileIncludeBindings = "On: the import asks whether to use the key bindings in the text.",
    profileGeneralMacros = MACROS, profileCharacterMacros = MACROS,
}

-- The switches of the menu's Profiles page; both pages share the answers and the import behind them.
local function BuildChoices(window, page)
    local import = window.import
    import.transfer, import.choices = Suite.HostBridge.ProfileTransfer(), {}
    for index, choice in ipairs(import.transfer and import.transfer.CHOICES or {}) do
        local row = A.Switch(page, A.PAD, 316 + (index - 1) * 30, A.CONTENT, Text(choice.label), function()
            import.transfer.Toggle(choice)
            Suite.Installer.Refresh()
        end)
        Explain(window, row, choice.label, HELP[choice.field] or choice.help)
        row.choice, import.choices[index] = choice, row
    end
end

local function BuildImport(window)
    local page = A.Page(window)
    window.import = { page = page, text = "" }
    local import = window.import
    BuildPaste(window, page)
    import.track = A.Fill(page, A.PAD, 242, A.CONTENT, 3, "idle")
    import.bar = A.Fill(page, A.PAD, 242, 1, 3, "accent", "ARTWORK")
    import.kind = A.Text(page, 15, A.PAD, 254, A.CONTENT, 20)
    import.detail = A.Text(page, 13, A.PAD, 276, A.CONTENT, 34, "soft")
    BuildChoices(window, page)
    import.label = A.Text(page, 14, A.PAD, 450, A.CONTENT, 18, "soft")
    import.label:SetText(Text("Name of the new profile"))
    import.name = A.Input(page, A.PAD, 474, A.CONTENT, 34, "", function(_, byPlayer)
        -- Another name is another profile: an import still running for the old one stops.
        if byPlayer then import.job = nil end
        Suite.Installer.Refresh()
    end)
    -- Room beyond the limit: a too long name is seen and refused, never cut to one that passes.
    import.name:SetMaxBytes(4 * Suite.Database.MAX_PROFILE_NAME_BYTES)
    import.plan = A.Text(page, 13, A.PAD, 520, A.CONTENT, 68, "soft")
end

-- Only a whole MSUF profile can bring macros or the Edit Mode layout, only action bars their key bindings.
local function Fits(found, choice)
    if found == nil or found.kind == "bundle" then return true end
    if choice.bindings then return found.id == "actionbars" end
    return found.kind == "frames" and not found.part
end

-- Why a text cannot be imported. Which part of it is damaged helps nobody; what to do about it does.
local function Refusal(reason)
    reason = tostring(reason)
    -- Sentences for the player begin with a capital, what the decoders say does not. Only this one says what to do.
    if reason ~= "finish editing the variant first" and (reason:find("^Invalid ") or reason:find("^%l")) then
        return Text("This text is incomplete or not an MSUF profile. Copy the whole text and paste it again.")
    end
    return Suite.StatusText(reason, Text)
end

local function PaintChoices(import)
    for _, row in ipairs(import.choices) do
        local on, available = import.transfer.State(row.choice)
        local fits = Fits(import.found, row.choice)
        A.SetOn(row, on and fits)
        A.Enable(row, available and fits and not import.job and not import.reading)
    end
end

-- -> the checked name of the new profile, or nil and why
local function NewName(import)
    return Suite.SuiteProfiles.ImportOperations.NewName(import.name:GetText())
end

local function PaintImport(window, plan)
    local import = window.import
    local found, reason = import.found, import.reason
    local failed = not found and not import.reading and (import.text ~= "" or reason ~= nil)
    import.kind:SetText(PaintProgress(import) or found and KindText(found) or failed and Text("This text cannot be imported") or "")
    A.Tone(import.kind, failed and "danger" or "text")
    PaintChoices(import)
    import.detail:SetText(import.notice and Text(import.notice) or found and KindDetail(found)
        or reason and Refusal(reason) or "")
    import.label:SetShown(found ~= nil)
    import.name.box:SetShown(found ~= nil)
    local name, why = nil, nil
    if found then name, why = NewName(import) end
    import.plan:SetText(name and plan(name) or why and Suite.StatusText(why, Text) or "")
    A.Tone(import.plan, why and "danger" or "soft")
    A.Enable(window.next, name ~= nil and not import.job)
    window.next.caption:SetText(Text("Import and use"))
    if found then
        Suite.InstallerPreview.ShowProfile(window, Shown(found))
        window.dockTitle:SetText(name or KindText(found))
        window.dockText:SetText(Text("This is how the profile looks on your screen. Nothing has changed yet."))
    end
    return found ~= nil
end

-- change(action): runs one step of the import as the installer's own profile change; finish(name) shows the last page.
-- MSUF's transfer watches the steps for macros in the text.
function Start.Import(window, change, finish)
    local import = window.import
    if Suite.InCombat() or import.job or import.paste or not import.found then return end
    if not Suite.SuiteProfiles.IsCurrentReading(import.found) then
        -- Another profile became active meanwhile, and its settings would fill what the text leaves open.
        Start.SetImport(window, import.text)
        import.notice = "Settings changed. Review again before applying."
        return Suite.Installer.Refresh()
    end
    local name, reason = NewName(import)
    local transfer, kind, job = import.transfer, import.found.kind, nil
    if name then
        job, reason = Suite.SuiteProfiles.BeginImport(import.text, name, transfer == nil or transfer.IncludesBindings())
    end
    local context = transfer and transfer.Begin((kind == "module" or kind == "skin") and "module" or nil)
    local function Fail(why)
        import.job = nil
        Suite.Installer.Refresh()
        Suite.InstallerPages.Status(window, Refusal(why or "Profile import failed"), true)
    end
    if not job then return Fail(reason) end
    import.job, import.started = job, GetTime()
    Suite.Installer.Refresh()
    local ran, done, ok, why
    local function Advance()
        ran, why = change(function()
            done, ok, why = job:Step()
            return true, why
        end)
    end
    local function Step()
        if import.job ~= job then return end
        ran = false
        if transfer then transfer.Run(context, Advance) else Advance() end
        if not ran then return Fail(why) end
        if not done then
            import.kind:SetText(PaintProgress(import))
            return C_Timer.After(0, Step)
        end
        if not ok then return Fail(why) end
        import.job = nil
        -- Macros in the text are offered now; the reload waits for the answer, which they would not survive.
        import.asking = context ~= nil and context.incoming ~= nil
        finish(name)
        if not transfer then return end
        transfer.Finish(context, name, function()
            if not import.asking then return end
            import.asking = false
            Suite.Installer.Refresh()
            -- A fight during the question hid the window and took the controller from it.
            if window:IsShown() then Suite.Client.ResumeControllerWindow(window) end
        end, window)
    end
    C_Timer.After(0, Step)
end

------------------------------------------------------------------ existing profiles
local function BuildExisting(window)
    local page = A.Page(window)
    window.existing = { page = page, rows = {}, scroll = A.List(page, A.PAD, 146, 372, 380) }
    window.existing.plan = A.Text(page, 13, A.PAD, 544, A.CONTENT, 68, "soft")
end

local function ProfileRow(existing, index)
    local row = A.Tile(existing.scroll:GetScrollChild(), 0, (index - 1) * 44, 372, 38, function(self)
        existing.chosen = self.profileName
        Suite.Installer.Refresh()
    end)
    row.caption = A.Text(row, 14, 12, 0, 250, 38, "text")
    row.caption:SetJustifyV("MIDDLE")
    row.caption:SetWordWrap(false)
    row.state = A.Text(row, 13, 262, 0, 98, 38, "muted")
    row.state:SetJustifyV("MIDDLE")
    row.state:SetJustifyH("RIGHT")
    row.state:SetText(Text("In use"))
    existing.rows[index] = row
    return row
end

-- A profile nobody uses still holds the settings of the release it was last active with. The preview draws an
-- up-to-date copy, as for a pasted text; the profile itself is upgraded only when it is used.
local function Prepared(existing)
    local stored = Suite.Database.GetProfile(existing.chosen)
    if existing.stored ~= stored then
        existing.stored, existing.prepared = stored, stored and Suite.ProfileIO.PrepareTable(stored, false) or nil
    end
    return existing.prepared
end

local function PaintExisting(window)
    local existing, names = window.existing, Suite.SuiteProfiles.Names()
    local active = Suite.HostBridge.ActiveFrameProfileName()
    existing.scroll:GetScrollChild():SetHeight(math.max(380, #names * 44))
    for index, name in ipairs(names) do
        local row = existing.rows[index] or ProfileRow(existing, index)
        row.profileName = name
        row.caption:SetText(name)
        row.state:SetShown(name == active)
        A.Style(row, name == existing.chosen)
        row:Show()
    end
    for index = #names + 1, #existing.rows do existing.rows[index]:Hide() end
    local chosen = existing.chosen
    A.Enable(window.next, chosen ~= nil)
    window.next.caption:SetText(Text("Use this profile"))
    existing.plan:SetText(chosen and Text('This character then uses "%s". No profile is changed or deleted.'):format(chosen) or "")
    if not chosen then return false end
    Suite.InstallerPreview.ShowProfile(window, Prepared(existing), Suite.HostBridge.FrameProfile(chosen))
    window.dockTitle:SetText(chosen)
    window.dockText:SetText(Text("This is how the profile looks on your screen. Nothing has changed yet."))
    return true
end

------------------------------------------------------------------ page
-- choose(way): "quick", "full", "import" or "existing".
function Start.Build(window, page, choose)
    BuildNight(window)
    window.ways, window.startView = {}, "ways"
    for index = 1, 4 do window.ways[index] = Way(page, index, choose) end
    BuildImport(window)
    BuildExisting(window)
end

-- unanswered: the question about the macros of the import before is still open.
function Start.Reset(window, unanswered)
    Stop(window.import)
    Forget(window.import)
    window.import.box:SetText("")
    window.startView = "ways"
    window.existing.chosen, window.import.asking = nil, unanswered == true
    window.existing.stored, window.existing.prepared = nil, nil
end

local HEADS = {
    ways = { "How do you want to start?", "You can open this setup again at any time." },
    import = { "Import a profile", "Paste the text of a profile. You see it before anything changes." },
    existing = { "Use an existing profile", "Choose a profile to see it in the preview." },
}

-- shown: whether the first page is open. plan(name): what taking over a new profile does.
-- -> title and text of the rail, and whether the preview shows a profile
function Start.Paint(window, shown, session, plan)
    local view = window.startView
    window.import.page:SetShown(shown and view == "import")
    window.existing.page:SetShown(shown and view == "existing")
    if not shown then return end
    local ways = view == "ways" and Ways(session) or nil
    for index, tile in ipairs(window.ways) do
        local way = ways and ways[index]
        tile:SetShown(way ~= nil)
        if way then
            tile.way = way[1]
            tile.title:SetText(way[2])
            tile.text:SetText(way[3])
            A.Style(tile, index == 1)
        end
    end
    local preview = false
    if view == "import" then preview = PaintImport(window, plan)
    elseif view == "existing" then preview = PaintExisting(window) end
    window.night.title:SetText(Text("Welcome to MSUF Suite"))
    window.night.text:SetText(Text("See everything in the live preview. Nothing changes until you install."))
    return Text(HEADS[view][1]), Text(HEADS[view][2]), preview
end
