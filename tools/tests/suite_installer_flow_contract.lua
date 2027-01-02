-- What the setup was redesigned for: choices that are paid for once, a pasted or existing profile that is seen
-- before it changes anything, one sound per answer and no work once combat starts.
local root = assert(arg[1], "Suite root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local Click, Equal, Saved = H.Click, H.Equal, H.Saved
local PRESET, SCALE, REVIEW, SKIN, COMPLETE = 2, 5, 6, 7, 8
-- Continue from the preset to the scale and to the review.
local TO_SCALE, TO_REVIEW = 4, 5
local checks, client = 0, ""
local function Check(value, message)
    assert(value, client .. message)
    checks = checks + 1
end

-- Records the calls the redesign saves (count), the presets drawn, the sounds and the frames prepared.
local function Setup(forever, staged)
    local t = { count = {}, cues = {}, drawn = {}, prepared = {} }
    local preview = { Open = function() end }
    t.preview = preview
    t.suite = H.Setup({ root = root, forever = forever, msuf = { HostAPI = { GetSetupPreview = function() return preview end,
        GetProfileTransfer = function() return t.transfer end,
        PlaySetupSound = function(cue) t.cues[#t.cues + 1] = cue or "greeting" end } } })
    H.UseCodec(t.suite)
    H.UseImport(t.suite, staged)
    t.transfer = H.UseTransfer(root, t.suite)
    function preview.Prepare(frames)
        local ready = t.suite.CopyValue(frames)
        t.prepared[#t.prepared + 1] = { ready, t.suite.CopyValue(ready), frames, t.suite.CopyValue(frames) }
        return ready
    end
    function preview.Render(_, _, scene)
        t.drawn[#t.drawn + 1] = scene.layout or "profile"
        return true
    end
    for name, owner in pairs({ Build = t.suite.InstallerPreviewModel, PrepareProfile = t.suite.ProfileIO,
        Prepare = preview, Render = preview }) do
        local original = owner[name]
        owner[name] = function(...)
            t.count[name] = (t.count[name] or 0) + 1
            return original(...)
        end
    end
    MSUF_GlobalDB.profiles.Default = H.SampleFrames("mine")
    MSUF_DB = MSUF_GlobalDB.profiles.Default
    t.suite.DB.suite.modules.minimap.enabled = false
    return t
end

local function Completed(t, frame, name)
    local now = Saved(t.suite)
    Check(now.page == COMPLETE and frame.pages[COMPLETE]:IsVisible(), "no last page after taking over " .. name)
    Check(now.active == name and now.suite == name, name .. " is not in use for both")
    Check(now.status == "complete", "the setup of " .. name .. " is not complete")
    return now
end

-- run, and every screen frame after it, needs exactly these calls; layout: the preset they draw.
local function Costs(t, what, expected, run, layout)
    t.count, t.drawn = {}, {}
    run()
    H.RunTimers()
    local spent = {}
    for name, times in pairs(t.count) do spent[#spent + 1] = name .. " " .. times end
    Check(Equal(t.count, expected), what .. " cost: " .. table.concat(spent, ", "))
    Check(not layout or t.drawn[1] == layout, what .. " drew " .. tostring(t.drawn[1]))
end

local function Cost(t)
    local frame = H.Begin(t.suite, "full")
    local cards = frame.layoutCards
    local function CheckShort()
        local expected = { preMidnight = true, blizzard = true, cinematic = true, wayfarer = true }
        for _, card in ipairs(cards) do
            Check(card:IsVisible() == (expected[card.layout] == true), "unexpected starting choice: " .. card.layout)
        end
        Check(frame.wayfarer.goal:GetText() == t.suite.Text("Classic RPG style"), "fourth starting choice is not RPG")
    end
    CheckShort()
    Check(frame.cooldowns:IsVisible() and not frame.install:IsVisible(), "cooldown toggle hidden behind another page")
    Costs(t, "switching between starting choices and the complete list", {}, function()
        Click(frame.showLayouts)
        Check(frame.deck:IsVisible() and #cards == 10, "Steam Deck disappeared from the complete list")
        Click(frame.showLayouts)
        CheckShort()
        Click(frame.showLayouts)
    end)
    Costs(t, "the pointer over the presets", {}, function()
        for _, card in ipairs(cards) do
            card.scripts.OnEnter(card)
            card.scripts.OnLeave(card)
        end
    end)
    Costs(t, "the chosen preset again", {}, function() Click(cards[1]) end)
    Costs(t, "two fast clicks", { PrepareProfile = 1, Prepare = 1, Build = 1, Render = 1 }, function()
        Click(cards[2])
        Click(cards[3])
        Check(not next(t.count), "a click reads a preset by itself")
    end, cards[3].layout)
    Costs(t, "a click while another preset is read", { PrepareProfile = 2, Prepare = 1, Build = 1, Render = 1 }, function()
        Click(cards[4])
        table.remove(H.timers, 1).run()
        Click(cards[5])
    end, cards[5].layout)
    Costs(t, "a preset already seen", { Build = 1, Render = 1 }, function() Click(cards[1]) end, cards[1].layout)
    t.count = {}
    for _ = 1, TO_REVIEW do Click(frame.next) end
    Check(frame.pages[REVIEW]:IsVisible(), "Continue does not reach the review")
    Check(frame.review[4]:IsVisible() and frame.review[4].target == PRESET, "missing cooldown adjustment on review")
    Click(frame.review[4])
    Check(frame.cooldowns:IsVisible() and frame.preMidnight:IsVisible(), "review hid the presets or the cooldown choice")
    Click(frame.next)
    Check(frame.pages[REVIEW]:IsVisible(), "adjusting cooldowns did not return to review")
    Click(frame.review[1])
    Check(frame.preMidnight:IsVisible() and frame.cooldowns:IsVisible(), "preset adjustment hid the cooldown switch")
    Click(frame.next)
    for _ = 1, TO_REVIEW do Click(frame.back) end
    H.RunTimers()
    Check(frame.pages[PRESET]:IsVisible() and not t.count.PrepareProfile and not t.count.Prepare, "Continue and Back read again")
end

local function PreparedFrames(t)
    local frame, colors = H.Begin(t.suite, "full"), t.suite.InstallerFrameColors
    Click(frame.showLayouts)
    local panel = frame.layoutPreview
    local units, groups = panel.frameColors[1], panel.frameColors[2]
    local function Painted(layout)
        local raw, choices = t.suite.HostBridge.FactoryFramePreview(layout), colors.Choices()
        Check(Equal(panel.source.frames, choices and colors.Apply(raw, choices) or raw),
            layout .. ": colors after the preparation differ from colors before it")
    end
    for _, card in ipairs(frame.layoutCards) do
        Click(card)
        H.RunTimers()
        Click(frame.next)
        t.count = {}
        for index, tile in ipairs(units.buttons) do
            Click(tile)
            Click(groups.buttons[index % #groups.buttons + 1])
            Painted(card.layout)
        end
        Click(groups.unified)
        Click(panel.frameColorPage.swatches[3])
        Painted(card.layout)
        Check((t.count.Render or 0) > #units.buttons and not t.count.Prepare, "a color was not drawn or prepared the frames again")
        Click(frame.back)
    end
    Check(#t.prepared == #frame.layoutCards, "a preset was prepared more than once")
    for _, kept in ipairs(t.prepared) do
        Check(Equal(kept[1], kept[2]) and Equal(kept[3], kept[4]), "a color choice changed the kept frames")
    end
end

local function Paste(t, frame, text)
    t.suite.InstallerStart.SetImport(frame, text)
    Check(not frame.next:IsEnabled(), "Next is open before the text is read")
    H.RunTimers()
end

local function ReadText(t)
    local frame = H.Begin(t.suite, "import")
    local import, before = frame.import, Saved(t.suite)
    local function Shows(text, kind, name, detail)
        Paste(t, frame, text)
        Check(not detail or import.detail:GetText() == detail, kind .. " is explained as " .. tostring(import.detail:GetText()))
        Check(import.kind:GetText() == kind, "a text shows as " .. tostring(import.kind:GetText()) .. ", not as " .. kind)
        Check(frame.next:IsEnabled() == (name ~= nil) and frame.layoutPreview:IsShown() == (name ~= nil), kind .. ": Next or preview")
        Check(import.name.box:IsShown() == (name ~= nil) and (not name or import.name:GetText() == name), kind .. ": the name")
    end
    Shows(H.BUNDLE, "Complete Suite profile", "Friend", "Brings its own frames and modules.")
    local broken = "This text is incomplete or not an MSUF profile. Copy the whole text and paste it again."
    Shows("some words", "This text cannot be imported", nil, broken)
    Shows(H.BUNDLE:sub(1, 20), "This text cannot be imported", nil, broken)
    for _, reason in ipairs({ "could not decode compact profile string (MSUF3)", "Invalid legacy suite profile",
        "unterminated string at byte 512", "unterminated table", "decode-failed" }) do
        H.refuse = reason
        Shows(H.FRAMES, "This text cannot be imported", nil, broken)
    end
    H.refuse = "finish editing the variant first"
    Shows(H.FRAMES, "This text cannot be imported", nil, H.refuse)
    H.refuse = nil
    Shows(H.FRAMES, "MSUF frame profile", "Friend", "Your Suite modules stay as they are.")
    Shows(H.PART, "Some MSUF frame settings", "Imported profile",
        "What the text leaves out uses MSUF's defaults. Your Suite modules stay as they are.")
    Shows("", "")
    -- A bundle with a skin this account cannot take is refused before it is offered.
    local skinless = 'This text has a skin. Turn on the addon "MSUF Suite - Skinning" to use it.'
    Shows(H.SKINNED, "This text cannot be imported", nil, skinless)
    -- The first bundles leave their skin out then, so no skin is announced.
    Shows(H.OLD, "Complete Suite profile", "Friend", "Brings its own frames and modules.")
    -- A switched off skin engine cannot take the text; one that is on but not loaded reads it with the import.
    Shows("MSKIN1:x", "This text cannot be imported", nil, skinless)
    H.addons.MSUF_Suite_Skin = true
    Shows(H.SKINNED, "Complete Suite profile", "Friend", "The preview does not show the skin. Brings its own frames and modules.")
    Shows("MSKIN1:x", "Skin settings", "Imported profile",
        "The preview does not show the skin. Everything else is copied from your current profile.")
    H.addons.MSUF_Suite_Skin = nil
    Shows(H.MODULE, "Settings of one module: Chat", "Imported profile", "Everything else is copied from your current profile.")
    import.name:SetText("Default")
    import.name.scripts.OnTextChanged(import.name)
    Check(not frame.next:IsEnabled(), "a new profile may take the name of an existing one")
    t.suite.InstallerStart.SetImport(frame, H.BUNDLE)
    Paste(t, frame, H.MODULE)
    Check(import.found.kind == "module" and import.name:GetText() == "Imported profile", "an older text won over the last one")
    Check(Equal(Saved(t.suite), before), "reading a text changed saved settings")
    -- The answer of a finished reading stays: another step does not go on to the import behind it.
    local reading, done, found, reason = t.suite.SuiteProfiles.BeginReading(H.BUNDLE, "Unused"), nil, nil, nil
    repeat done, found = reading:Step() until done
    local again, same = reading:Step()
    Check(found and again and same == found and Equal(Saved(t.suite), before), "a finished reading was read again")
    reading = t.suite.SuiteProfiles.BeginReading("some words", "Unused")
    repeat done, found, reason = reading:Step() until done
    again, same, done = reading:Step()
    Check(not found and reason and again and not same and done == reason, "a refused reading forgot its reason")
    -- Pasted frames go with their text.
    t.prepared, t.drawn, found = {}, {}, nil
    for _ = 1, 6 do Paste(t, frame, H.FRAMES) end
    t.prepared = {}
    collectgarbage()
    collectgarbage()
    local kept = 0
    for _ in pairs(frame.layoutPreview.bases) do kept = kept + 1 end
    Check(kept <= 2, "the window keeps the frames of " .. kept .. " texts")
end

-- Refused once, then cut by combat, then done. -> the modules of the new profile and those of the old one
local function Import(t, text, name, frames)
    local frame, before = H.Begin(t.suite, "import"), Saved(t.suite)
    Paste(t, frame, text)
    H.refuse = "Refused"
    Click(frame.next)
    H.RunTimers()
    Check(Equal(Saved(t.suite), before), "a failed import changed saved settings or completed the setup")
    Check(frame.status:GetText() == "Refused" and frame.import.page:IsVisible(), "a failed import does not say why")
    H.refuse = nil
    Click(frame.next)
    table.remove(H.timers, 1).run()
    if t.suite.Installer.state.page ~= COMPLETE then
        H.StartCombat(frame)
        H.RunTimers()
        H.combat = false
        Check(Equal(Saved(t.suite), before), "an import went on after combat started")
        Paste(t, H.Begin(t.suite, "import"), text)
        Click(frame.next)
        H.RunTimers()
    end
    local now = Completed(t, frame, name)
    Check(now.frames[name].saved == frames, name .. " has the frames " .. tostring(now.frames[name].saved))
    Check(Equal(now.frames.Default, before.frames.Default) and Equal(now.modules.Default, before.modules.Default),
        "an import changed the old profile")
    return now.modules[name], before.modules.Default
end

-- The switches of MSUF's Profiles page: the answers are MSUF's own, and the import behind the button follows them.
local function Choices(t)
    local frame, menu = H.Begin(t.suite, "import"), H.host.MSUF2
    local import, begin, bindings = frame.import, t.suite.SuiteProfiles.BeginImport, nil
    t.suite.SuiteProfiles.BeginImport = function(text, name, include)
        bindings = include
        return begin(text, name, include)
    end
    local editMode, keys, general, character = unpack(import.choices)
    Check(#import.choices == 4 and keys.on and not editMode.on and not general.on and not character.on, "the answers do not start as MSUF's own")
    for _, row in ipairs(import.choices) do
        local title = frame.night.title:GetText()
        row.scripts.OnEnter(row)
        local text = frame.night.text:GetText()
        Check(frame.night.title:GetText() == row.choice.label and text:find("^On: ") and not text:find("xport"),
            "a switch does not explain what it does here")
        row.scripts.OnLeave(row)
        Check(frame.night.title:GetText() == title, "the help of a switch stayed")
        Click(row)
    end
    Check(H.reviews == 1, "a review of the Profiles page outlives another answer about key bindings")
    Check(menu.profileIncludeBlizzardEM and H.editMode and menu.profileIncludeBindings == false and menu.profileGeneralMacros
        and menu.profileCharacterMacros and editMode.on and not keys.on and general.on and character.on, "a switch did not reach MSUF")
    Click(character)
    -- What a text can bring: key bindings, macros and the Edit Mode layout.
    for text, brings in pairs({ [H.MODULE] = { false, false }, [H.BARS] = { true, false }, [H.PART] = { false, false },
        [H.FRAMES] = { false, true }, [H.BUNDLE] = { true, true } }) do
        t.suite.InstallerStart.SetImport(frame, text)
        Check(not keys:IsEnabled() and not general:IsEnabled() and not editMode:IsEnabled(), "a switch changes a text that is being read")
        H.RunTimers()
        Check(keys:IsEnabled() == brings[1] and general:IsEnabled() == brings[2] and editMode:IsEnabled() == brings[2]
            and general.on == brings[2], text .. " offers what it cannot bring, or not what it can")
    end
    Paste(t, frame, H.BUNDLE)
    local macro = { name = "Heal", icon = 1, body = "/cast Heal" }
    H.macros = { general = { macro }, character = { { name = "Own", icon = 1, body = "/dance" } } }
    Click(frame.next)
    Check(not keys:IsEnabled() and not general:IsEnabled() and import.bar:IsShown(), "the switches stay open or no bar while an import runs")
    H.RunTimers()
    Check(bindings == false, "key bindings came although they are off")
    Completed(t, frame, "Friend")
    Check(H.asked and H.asked.strata == "FULLSCREEN_DIALOG" and #H.made == 0, "macros came without a question in front of the setup")
    Check(not frame.next:IsEnabled() and not frame.close:IsEnabled(), "a reload can drop the question about the macros")
    H.asked.onAccept()
    Check(#H.made == 1 and H.made[1] == "Heal", "not exactly the chosen macros were added")
    Check(frame.next:IsEnabled() and frame.close:IsEnabled(), "the answer does not open the reload")
    frame:Hide()
    H.macros, H.asked = { general = { macro } }, nil
    frame = H.Begin(t.suite, "import")
    Paste(t, frame, H.FRAMES)
    Click(frame.next)
    H.RunTimers()
    H.asked.onCancel()
    Check(frame.next:IsEnabled() and #H.made == 1, "a refused macro came anyway or keeps the reload closed")
    frame:Hide()
    H.asked = nil
    frame = H.Begin(t.suite, "import")
    Paste(t, frame, H.FRAMES)
    Click(frame.next)
    H.RunTimers()
    H.otherProfile = true
    H.asked.onAccept()
    Check(#H.made == 1 and frame.next:IsEnabled() and frame.close:IsEnabled(),
        "an answer after a profile switch added macros or keeps the reload closed for good")
    H.otherProfile = false
    t.suite.SuiteProfiles.BeginImport = begin
end

-- Back, another text or a closed window end an import that has not been applied.
local function Stopped(t)
    for what, stop in pairs({ Back = function(frame) Click(frame.back) end, Close = function(frame) frame:Hide() end,
        ["another text"] = function(frame) t.suite.InstallerStart.SetImport(frame, H.MODULE) end }) do
        local frame = H.Begin(t.suite, "import")
        Paste(t, frame, H.BUNDLE)
        local before = Saved(t.suite)
        Click(frame.next)
        table.remove(H.timers, 1).run()
        stop(frame)
        H.RunTimers()
        Check(Equal(Saved(t.suite), before) and not frame.import.job, what .. " did not end the import")
        frame:Hide()
    end
    -- Back while a text is still read: the page is empty again instead of calling the text broken.
    local frame = H.Begin(t.suite, "import")
    t.suite.InstallerStart.SetImport(frame, H.BUNDLE)
    Click(frame.back)
    H.RunTimers()
    H.Way(frame, "import")
    Check(frame.import.kind:GetText() == "" and frame.import.box:GetText() == "" and not frame.import.found, "a half read text stayed")
    -- A text that was read to its end is still there.
    Paste(t, frame, H.BUNDLE)
    Click(frame.back)
    H.Way(frame, "import")
    Check(frame.import.found and frame.next:IsEnabled(), "Back forgot a text that was read")
    frame:Hide()
end

-- Keeping the frames replaces the Suite settings of the profile in use: only of the one the review named.
local function OtherProfile(t)
    MSUF_GlobalDB.profiles.Raid = H.SampleFrames("raid")
    t.suite.RootDB.profiles.Raid = t.suite.CopyValue(t.suite.RootDB.profiles.Default)
    local installer = t.suite.Installer
    local frame = H.Begin(t.suite, "full")
    installer.state.keepFrames = true
    installer.Refresh()
    for _ = 1, TO_REVIEW do Click(frame.next) end
    Check(frame.dockText:GetText():find('"Default"', 1, true), "the review does not name the profile")
    assert(MSUF_SwitchProfile("Raid"))
    local before = Saved(t.suite)
    if frame:IsShown() then Click(frame.next) end
    Check(Equal(Saved(t.suite), before), "Install replaced the settings of a profile the review never named")
    Check(frame.status:GetText() == "Settings changed. Review again before applying."
        and frame.dockText:GetText():find('"Raid"', 1, true), "the review does not name the other profile")
    Click(frame.next)
    local now = Completed(t, frame, "Raid")
    Check(Equal(now.modules.Default, before.modules.Default) and not Equal(now.modules.Raid, before.modules.Raid),
        "the second press installed something else")
    frame:Hide()
    -- A changed color makes a new profile, with the frames of the one that was in use.
    assert(MSUF_SwitchProfile("Default") and t.suite.Database.Activate("Default"))
    frame = H.Begin(t.suite, "full")
    Check(frame.directInstall:IsVisible() and not frame.install:IsVisible(), "direct installation is not guarded")
    Click(frame.directInstall)
    Check(frame.install:IsVisible(), "direct installation needs a confirmation")
    installer.state.keepFrames = true
    installer.Refresh()
    Check(not frame.install:IsVisible() and not frame.directInstall:IsVisible(), "the settings in use can be replaced without the review")
    Click(frame.next)
    Click(frame.layoutPreview.frameColors[1].buttons[2])
    for _ = 2, TO_REVIEW do Click(frame.next) end
    assert(MSUF_SwitchProfile("Raid"))
    before = Saved(t.suite)
    if frame:IsShown() then Click(frame.next) end
    Check(Equal(Saved(t.suite), before) and frame.dockText:GetText():find('"Raid"', 1, true),
        "Install took over the frames of a profile the review never named")
    frame:Hide()
end

-- What can change between reading a text and applying it: the profile behind it, the text and the name.
local function Meanwhile(t)
    MSUF_GlobalDB.profiles.Raid = H.SampleFrames("raid")
    t.suite.RootDB.profiles.Raid = t.suite.CopyValue(t.suite.RootDB.profiles.Default)
    t.suite.RootDB.profiles.Raid.suite.modules.minimap.enabled = true
    local frame = H.Begin(t.suite, "import")
    local import, box = frame.import, frame.import.box
    Paste(t, frame, H.MODULE)
    Check(not import.found.profile.suite.modules.minimap.enabled, "one module is not shown beside the active profile")
    assert(MSUF_SwitchProfile("Raid"))
    assert(t.suite.Database.Activate("Raid"))
    local before = Saved(t.suite)
    Click(frame.next)
    H.RunTimers()
    Check(Equal(Saved(t.suite), before), "a text shown beside one profile was applied beside another")
    Check(import.detail:GetText() == "Settings changed. Review again before applying." and frame.next:IsEnabled()
        and import.found.profile.suite.modules.minimap.enabled, "the text is not shown again beside the new profile")
    for what, change in pairs({ ["another text"] = function() box.scripts.OnTextChanged(box, true) end,
        ["another name"] = function()
            import.name:SetText("Other")
            import.name.scripts.OnTextChanged(import.name, true)
        end }) do
        Paste(t, frame, H.BUNDLE)
        Click(frame.next)
        -- The client reports the name the setup wrote itself a frame later.
        import.name.scripts.OnTextChanged(import.name, false)
        Check(import.job ~= nil, "the suggested name stopped the import")
        while import.job.completed < import.job.total - 1 do table.remove(H.timers, 1).run() end
        change()
        H.RunTimers()
        Check(Equal(Saved(t.suite), before) and not import.job, what .. " did not stop the import that was about to apply")
        if box.scripts.OnUpdate then box.scripts.OnUpdate(box) end
    end
    box.scripts.OnChar(box)
    frame:Hide()
    Check(not import.paste and not box.scripts.OnUpdate, "a closed window keeps an unfinished paste")
    local started = os.clock()
    Check(not t.suite.SuiteProfiles.ImportOperations.NewName("A" .. (" "):rep(20000) .. "B") and os.clock() - started < .5,
        "a name of blanks holds the game")
    -- The box cuts what is typed: what it keeps of a too long name must still be too long.
    local long = ("N"):rep(80) .. " and more"
    local name, why = t.suite.SuiteProfiles.ImportOperations.NewName(long:sub(1, frame.import.name.maxBytes))
    Check(not name and why == "This name is too long.", "a too long name is cut and taken, or the reason is wrong: " .. tostring(why))
    name, why = t.suite.SuiteProfiles.ImportOperations.NewName("A\tB")
    Check(not name and why == "Enter a new profile name", "a short name with a forbidden sign is called too long")
end

-- Quick can switch to the current frames after the handoff. Replacing modules needs a review.
local function QuickCurrent(t)
    local installer, nothing = t.suite.Installer, function() end
    for _, staged in ipairs({ false, true }) do
        assert(installer.Open(nil, false, "wayfarer", { quick = true, factory = staged and nothing or nil,
            onBack = nothing, onInstall = nothing, onLater = nothing, onImport = nothing }))
        local frame = MSUFSuiteInstallFrame
        H.RunTimers()
        local before = Saved(t.suite)
        Check(frame.cooldowns:IsVisible() and not frame.directInstall:IsVisible(), "wrong actions in quick setup")
        Click(staged and frame.frameSources[2] or frame.keepFrames)
        H.RunTimers()
        for _ = 1, 3 do Click(frame.next) end
        before.page = REVIEW
        Check(frame.pages[REVIEW]:IsVisible() and Equal(before, Saved(t.suite)), "Quick replaced the current profile before review")
        Check(frame.targets[1].name:GetText() == "Default" and not frame.targets[2]:IsShown(), "review lost the active profile")
        Check(frame.next.caption:GetText() == "Install and reload", "review does not announce the reload")
        Click(frame.review[1])
        Click(staged and frame.frameSources[1] or frame.keepFrames)
        Click(frame.next)
        Check(frame.pages[REVIEW]:IsVisible() and frame.targets[2]:IsShown(), "changing the source lost the review")
        Click(frame.back)
        before.page = SKIN
        Check(frame.step:GetText() == "3 / 3" and Equal(before, Saved(t.suite)), "Back from review applied changes")
        frame:Hide()
    end
end

-- A new profile takes three steps. "Later" leaves the question open.
local function Quick(t)
    local installer, nothing = t.suite.Installer, function() end
    local before = Saved(t.suite)
    assert(installer.Open(nil, false, t.suite.InstallerProfiles.DefaultLayout, { quick = true,
        onBack = nothing, onInstall = nothing, onLater = nothing, onImport = nothing }))
    local frame = MSUFSuiteInstallFrame
    H.RunTimers()
    Check(frame.status:GetText() == "", "the quick setup announces an install on its first step")
    Click(frame.next)
    Check(frame.status:GetText() == "", "the quick setup announces an install before its last step")
    Click(frame.next)
    Check(frame.status:GetText():find("Install creates the profile", 1, true), "the last quick step does not say what it does")
    Click(frame.back)
    -- From the picture to a module and to the frames: that is this last step again, not one more.
    local install = frame.next.caption:GetText()
    frame.layoutPreview.navigate("minimap")
    Check(frame.step:GetText() == "2 / 3", "a look at a module moves the quick setup to another step: " .. frame.step:GetText())
    frame.layoutPreview.navigate("frames")
    Check(frame.next.caption:GetText() == install and installer.state.origin == nil, "the picture led to the step without its button")
    -- The full setup has no switch for the player castbar, so an answer from the short one does not go along.
    local labels, left = function() return "Quick", "Full" end, 0
    frame:Hide()
    assert(installer.Open(nil, false, t.suite.InstallerProfiles.DefaultLayout, { modeLabels = labels, frameNotice = "Two frames",
        onBack = function() left = left + 1 end, onInstall = nothing, onLater = nothing, onImport = nothing }))
    H.Way(frame, "quick")
    Click(frame.next)
    local colors = t.suite.InstallerFrameColors
    colors.SetPlayerCastbar(false)
    Click(frame.back)
    Click(frame.next)
    Check(colors.Choices().playerCastbar == false, "Back forgot the player castbar")
    local cast = frame.quickButtons[1]
    Check(cast.key == "cast", "fixture: the first quick switch is not the player castbar")
    Click(cast)
    Check(colors.Choices() == nil, "a castbar turned back counts as a choice")
    Click(cast)
    -- A module another addon owns is off, but not by the player.
    frame.quickBlocked = { minimap = "SexyMap" }
    installer.Refresh()
    local _, changed = t.suite.InstallerModules.Count(frame, frame.layoutPreview.source.profile,
        t.suite.InstallerModules.PreviewChoices(frame, installer.state.overrides))
    Check(changed == 0, "a module another addon owns counts as a change of the player")
    frame.quickBlocked = {}
    -- A module whose addon is off cannot run yet, but the profile keeps the choice: the switch shows what Install writes.
    local suite, bars = t.suite.Suite, frame.quickButtons[2]
    Check(bars.key == "actionbars", "fixture: the second quick switch is not the action bars")
    local available = suite.Availability
    suite.Availability = function(id) if id == "actionbars" then return false, "Addon is off" end return available(id) end
    installer.Refresh()
    local function Written()
        return t.suite.InstallerModules.Enabled(frame.layoutPreview.source.profile, "actionbars", installer.state.overrides)
    end
    Check(bars.on == true and Written() == true and frame.quickHint:GetText():find("Addon is off", 1, true),
        "the quick switch hides that an unavailable module is written as on")
    Click(bars)
    Check(bars.on == false and Written() == false, "the quick switch of an unavailable module does nothing")
    Click(bars)
    suite.Availability = available
    installer.Refresh()
    Click(frame.back)
    Click(frame.back)
    H.Way(frame, "full")
    Check(colors.Choices() == nil, "the full setup keeps an answer it does not show")
    -- Each way keeps its own module choices, as the quick setup shows only a few of them.
    local state = installer.state
    local function Chosen() return state.overrides end
    Chosen().bags = false
    Click(frame.back)
    H.Way(frame, "quick")
    Check(Chosen().bags == nil, "the quick setup installs a module choice it does not show")
    Click(frame.back)
    H.Way(frame, "full")
    Check(Chosen().bags == false, "a look at the quick setup lost the module choices")
    -- A module turned off stays off in the next preset too; one that is back to its preset is no choice of the player.
    local first = state.selected
    for _, card in ipairs(frame.layoutCards) do if card.layout ~= first then Click(card) break end end
    Check(state.selected ~= first and Chosen().bags == false, "another preset forgot the module choices")
    Chosen().bags = nil
    for _ = 1, 3 do Click(frame.next) end
    for _, row in ipairs(frame.moduleRows) do
        if row.id == "chat" then
            Click(row)
            Check(Chosen().chat ~= nil, "fixture: the module row does nothing")
            Click(row)
        end
    end
    Check(Chosen().chat == nil, "a module turned back counts as a choice")
    for _ = 1, 3 do Click(frame.back) end
    Chosen().bags = false
    -- Combat is no answer: the first setup comes back once it ends.
    local after
    t.suite.Suite.started, installer.deferred = true, nil
    t.suite.CombatGate = { RunOrDefer = function(_, run) after = run end }
    frame.scripts.OnShow(frame)
    H.StartCombat(frame)
    Check(not frame:IsShown() and installer.IsFirstRunPending() and left == 0, "combat answered the first setup")
    H.combat = false
    after()
    Check(frame:IsShown() and left == 0, "the first setup does not come back after combat")
    -- It goes on where the player was, with every choice.
    H.RunTimers()
    Check(state.page == PRESET and state.selected ~= first and Chosen().bags == false and frame.layoutPreview.layoutScene,
        "combat forgot the choices of the first setup")
    Check(frame.status:GetText() == "Two frames", "the notice about a second frame addon is gone after combat")
    Click(frame.close)
    Check(not installer.IsFirstRunPending() and Saved(t.suite).status == before.status, "later was kept as an answer")
    assert(installer.Open())
    Check(frame.close.caption:GetText() == "Skip Suite Setup", "the setup cannot be skipped after a later")
    Click(frame.close)
    Check(Saved(t.suite).status == "skipped", "the skipped setup asks again")
    assert(installer.Open())
    Check(frame.close.caption:GetText() == "Close without installing", "an answered setup offers to skip")
    frame:Hide()
end

-- A double-click is one answer: its second half does not press what appears under the mouse.
local function DoubleClick(t)
    local installer, nothing, time = t.suite.Installer, function() end, GetTime
    -- One click after another at the same place; second: what is under the mouse by then.
    local function Twice(first, second)
        local at = time()
        GetTime = function() return at end
        Click(first)
        H.RunTimers()
        at = at + .2
        second()
        GetTime = time
        H.RunTimers()
    end
    local reload, reloads, opened = ReloadUI, 0, 0
    ReloadUI = function() reloads = reloads + 1 end
    t.preview.Open = function() opened = opened + 1 end
    assert(installer.Open())
    local frame = MSUFSuiteInstallFrame
    for _, tile in ipairs(frame.ways) do
        if tile.way == "full" then Twice(tile, function() frame.layoutPreview.navigate("frames") end) end
    end
    Check(not frame.layoutPreview.selectedModule, "a click that is not taken marks a part of the picture")
    Check(installer.state.page == PRESET and opened == 0, "a double-click on the way opens the large picture")
    for _ = 1, TO_REVIEW do Click(frame.next) end
    Twice(frame.back, function() Click(frame.back) end)
    Check(installer.state.page == REVIEW - 1, "a double-click on Back goes two pages back")
    Click(frame.next)
    Twice(frame.next, function() Click(frame.next) end)
    Check(installer.state.page == COMPLETE and frame:IsShown() and reloads == 0, "a double-click on Install skips the last page")
    Click(frame.next)
    Check(reloads == 1, "the last page does not reload")
    frame:Hide()
    -- The scale slider lies where the review's row was.
    H.Begin(t.suite, "full")
    for _ = 1, TO_SCALE do Click(frame.next) end
    Click(frame.scaleToggle)
    Click(frame.presets[1])
    Click(frame.next)
    for _, row in ipairs(frame.review) do
        if row.target == SCALE then Twice(row, function() frame.scaleSlider:SetValue(.95) end) end
    end
    local state = installer.state
    Check(state.page == SCALE and state.scalePreset == "pixel" and frame.scaleSlider:GetValue() == state.scale,
        "a double-click on the review's row moves the scale: " .. tostring(state.scalePreset) .. " " .. tostring(state.scale))
    frame.scaleSlider:SetValue(.95)
    Check(state.scalePreset == "custom" and state.scale == .95, "the scale slider does nothing")
    frame:Hide()
    assert(installer.Open())
    local switch = frame.import.choices[1]
    local before = t.transfer.State(switch.choice)
    for _, tile in ipairs(frame.ways) do
        if tile.way == "import" then Twice(tile, function() Click(switch) end) end
    end
    Check(frame.import.page:IsVisible() and t.transfer.State(switch.choice) == before, "a double-click on the import turns a switch")
    Click(switch)
    Check(t.transfer.State(switch.choice) ~= before, "fixture: the switch does nothing")
    Click(switch)
    frame:Hide()
    ReloadUI, t.preview.Open = reload, nothing
    assert(installer.Open(nil, false, t.suite.InstallerProfiles.DefaultLayout, { quick = true,
        onBack = nothing, onInstall = nothing, onLater = nothing, onImport = nothing }))
    H.RunTimers()
    local now = 100
    GetTime = function() return now end
    Click(frame.next)
    local before = Saved(t.suite)
    now = 100.2
    Click(frame.next)
    Check(frame:IsShown() and installer.state.page == 3 and Equal(Saved(t.suite), before), "a double-click on Continue installs")
    now = 100.4
    Click(frame.next)
    before = Saved(t.suite)
    now = 100.6
    Click(frame.next)
    Check(frame:IsShown() and installer.state.page == SKIN and Equal(Saved(t.suite), before), "a double-click on Continue installs")
    now = 101
    Click(frame.next)
    GetTime = time
    Check(Saved(t.suite).status == "complete", "the second click of a player does nothing")
end

-- The window style: a choice of its own over the preset's palette, written with the profile and kept for its reset.
local function WindowStyle(t)
    local installer, suite, state = t.suite.Installer, t.suite, t.suite.Installer.state
    local function Step(way, preserve)
        assert(installer.Open(nil, preserve))
        local frame = MSUFSuiteInstallFrame
        frame.scripts.OnShow(frame)
        H.Way(frame, way)
        -- This preset leaves the account's skin switch alone.
        Click(frame.showLayouts)
        Click(frame.modernDark)
        H.RunTimers()
        for _ = 1, 2 do Click(frame.next) end
        Check(state.page == SKIN and frame.skins[1]:IsVisible(), "the window style is not the step after the colors")
        return frame
    end
    -- Without the skin addon the styles stay in view and say why they cannot be chosen.
    local frame = Step("full")
    for _, tile in ipairs(frame.skins) do Check(not tile:IsEnabled(), "a style can be chosen without the skin addon") end
    Check(not frame.skinStage:IsShown() and frame.dockTitle:GetText() == "Skinning is off", "the missing skin addon is not explained")
    frame:Hide()
    H.addons = { MSUF_Suite_Skin = true }
    local engine = H.FakeSkin()
    MapkoSkin = engine
    local asked
    local white = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end })
    engine.ProfileIO.PrepareProfile = function(text)
        asked = text
        return { enabled = true, icons = { microMenu = {} }, theme = { look = "custom", colors = white }, geometry = { radius = 4 } }
    end
    local function Install(tile, keep)
        frame = Step("full")
        Check(state.skin == nil and frame.skinStage:IsVisible() and not frame.fullScreen:IsVisible(), "a new setup keeps the last window style")
        if tile > 1 then Click(frame.skins[tile]) end
        local label = frame.skins[tile].title:GetText()
        Check(frame.steps[3].detail:GetText() == label and frame.dockTitle:GetText() == label, "the chosen style is not named: " .. label)
        if keep then
            for _ = 1, 2 do Click(frame.back) end
            Click(frame.keepFrames)
            for _ = 1, 2 do Click(frame.next) end
        end
        for _ = 3, TO_REVIEW do Click(frame.next) end
        local row = frame.review[3]
        Check(row.detail:GetText() == label and row.target == SKIN, "the review does not name the window style")
        suite.RootDB.skinEnabled = false
        Click(frame.next)
        Check(state.page == COMPLETE, "the install failed: " .. tostring(frame.status:GetText()))
        return engine.Database.GetProfile(engine.Database.GetActiveProfileName()), suite.DB.suite.resetPreset, suite.RootDB.skinEnabled
    end
    local skin, preset, on = Install(1)
    Check(skin.theme.look == "custom" and skin.blizzardWindowsEnabled == nil and preset.skin == nil and not on, "no choice changed the preset's skin")
    for _, keep in ipairs({ false, true }) do
        skin, preset, on = Install(3, keep)
        Check(skin.theme.look == "midnight" and preset.skin == "midnight" and on == true, "Midnight Blue was not installed")
        Check(not skin.icons.microMenu.keepWithBlizzardWindows, "a window style changes when the Micro Bar shows")
        Check(suite.SuiteProfiles.PageSkinDefaults(engine).theme.look == "midnight" and asked, "the page's reset forgets the window style")
        skin, preset = Install(#frame.skins, keep)
        Check(skin.theme.look == "custom" and skin.blizzardWindowsEnabled == false and preset.skin == "blizzard", "Blizzard's windows get a skin")
        Check(skin.icons.microMenu.keepWithBlizzardWindows == true, "Blizzard's windows take the preset's Micro Bar away")
    end
    local Clean = suite.Presets.ResetSelection
    Check(Clean({ layout = "yulu", skin = "midnight" }).skin == "midnight" and Clean({ layout = "yulu", skin = "gone" }).skin == nil
        and Clean({ layout = "yulu", skin = "blizzard", look = "blizzard" }).look == nil, "an unknown window style stays in the profile")
    MapkoSkin, H.skin, H.addons = nil, nil, {}
end

-- The one pixel edges of the buttons need a window that starts on a whole pixel: between two of them single sides drop out.
local function WholePixels(t)
    local UNIT, A, frame = 768 / 1440, t.suite.InstallerAppearance, H.Begin(t.suite, "full")
    PixelUtil = { GetNearestPixelSize = function(size, scale) return math.floor(size * scale / UNIT + .5) * UNIT / scale end }
    local left, top, points, SetPoint = 117.25, 700.25, {}, frame.SetPoint
    function frame:GetLeft() return left end
    function frame:GetTop() return top end
    function frame:SetPoint(...) points[#points + 1] = (...) return SetPoint(self, ...) end
    local function OnPixel(x, y, message)
        local point, parent, relative, atX, atY = unpack(frame.point)
        Check(point == "TOPLEFT" and parent == UIParent and relative == "BOTTOMLEFT", message .. ": the window is not placed by its corner")
        for value, wanted in pairs({ [atX] = x, [atY] = y }) do
            local pixels = value * frame:GetEffectiveScale() / UNIT
            Check(math.abs(pixels - math.floor(pixels + .5)) < .001 and math.abs(value - wanted) < 1, message .. ": the window starts between two pixels")
        end
    end
    A.Fit(frame)
    Check(points[1] == "CENTER", "the window is not centered first")
    OnPixel(left, top, "opened")
    left, top, points = 20.6, 650.3, {}
    frame.scripts.OnDragStop(frame)
    OnPixel(left, top, "dragged")
    A.Fit(frame)
    for _, point in ipairs(points) do Check(point ~= "CENTER", "a window the player moved jumps back to the center") end
    PixelUtil = nil
    frame:Hide()
end

-- The last page has a reload to offer: a fight only puts it off. A player who closes it is done with it.
local function LastPage(t)
    local after, frame = nil, H.Begin(t.suite, "full")
    t.suite.CombatGate = { RunOrDefer = function(_, run) after = run end }
    for _ = 0, TO_REVIEW do Click(frame.next) end
    local undo = frame.done[1].detail:GetText()
    -- The game asks about the macros of an import: the reload still waits for the answer.
    frame.import.asking = true
    H.StartCombat(frame)
    H.combat = false
    Check(not frame:IsShown() and after ~= nil, "combat leaves the last page open, or for good")
    after()
    Check(frame.import.asking and not frame.next:IsEnabled() and not frame.close:IsEnabled(), "a fight answers the question about the macros")
    frame.import.asking = false
    t.suite.Installer.Refresh()
    Check(frame:IsShown() and frame.pages[COMPLETE]:IsVisible() and frame.done[1].detail:GetText() == undo, "the last page came back wrong")
    after = nil
    frame:Hide()
    Check(after == nil, "a closed last page comes back")
    H.Begin(t.suite, "full")
    for _ = 0, TO_REVIEW do Click(frame.next) end
    H.StartCombat(frame)
    H.combat = false
    H.Begin(t.suite, "import")
    after()
    Check(frame.import.page:IsVisible(), "the old last page replaced the setup that is open")
    frame:Hide()
end

-- A fight while the game asks about imported macros: the window comes back below the question, the answer returns the controller.
local function Question(t)
    local after, resumed, frame = nil, 0, H.Begin(t.suite, "import")
    t.suite.CombatGate = { RunOrDefer = function(_, run) after = run end }
    t.suite.Client.ResumeControllerWindow = function() resumed = resumed + 1 end
    H.host.MSUF2.profileGeneralMacros = true
    H.macros = { general = { { name = "Hello", icon = 1, body = "/s hi" } } }
    Paste(t, frame, H.BUNDLE)
    Click(frame.next)
    H.RunTimers()
    Check(frame.import.asking and H.asked, "fixture: nothing is asked about the macros")
    H.StartCombat(frame)
    H.combat = false
    after()
    Check(frame:IsShown() and resumed == 0, "the setup takes the controller from the open question")
    H.asked.onAccept()
    Check(frame.next:IsEnabled() and resumed == 1, "the answer does not give the controller back to the setup")
    frame:Hide()
end

-- The large picture shows the chosen preset although its small one is still being read, and stays open.
local function FullScreen(t)
    local frame, opened = H.Begin(t.suite, "full"), nil
    local open, refresh = t.preview.Open, t.suite.Installer.Refresh
    t.preview.Open = function(_, layout) opened = layout end
    Click(frame.showLayouts)
    Click(frame.yulu)
    Check(frame.layoutPreview.loading and frame.layoutPreview.still:IsShown(), "fixture: the preset was read before")
    Click(frame.fullScreen)
    local drawn = 0
    t.suite.Installer.Refresh = function(...) drawn = drawn + 1 return refresh(...) end
    H.RunTimers()
    t.suite.Installer.Refresh, t.preview.Open = refresh, open
    Check(opened == "yulu" and drawn == 0, "the large picture shows " .. tostring(opened) .. " and is drawn over " .. drawn .. " times")
    -- A later step only looks closer. There too the picture is the one of the chosen preset.
    t.preview.Open = open
    Click(frame.nexus)
    Click(frame.next)
    local panel = frame.layoutPreview
    Check(panel.loading, "fixture: the step waits for no preset")
    Click(frame.fullScreen)
    H.RunTimers()
    Check(panel.zoom and panel.zoom:IsShown() and panel.layoutScene.layout == "nexus", "the large picture of a later step closes itself")
    frame:Hide()
end

-- A module clicked in the picture is the next step of the full setup; the review gets it back.
local function Picture(t)
    local COLORS, MODULES, SCALE = 3, 4, 5
    local frame = H.Begin(t.suite, "full")
    local navigate, state = frame.layoutPreview.navigate, t.suite.Installer.state
    Click(frame.next)
    navigate("minimap")
    Check(state.page == MODULES and frame.moduleFocus == "minimap", "a click in the picture does not open its module")
    Click(frame.next)
    Check(state.page == SCALE, "Continue after a click in the picture leads to page " .. state.page)
    Click(frame.next)
    navigate("frames")
    Check(state.page == COLORS, "the frames of the review do not open their colors")
    Click(frame.next)
    Check(state.page == REVIEW, "a step opened from the review does not return there")
    frame:Hide()
end

-- The box itself: a long paste is taken out in blocks, emptying it forgets the text, too much is refused.
local function PasteBox(t)
    local frame = H.Begin(t.suite, "import")
    local import = frame.import
    local box, seen, longest = import.box, {}, 0
    local read = t.suite.InstallerStart.SetImport
    t.suite.InstallerStart.SetImport = function(window, text, reason) seen = { text, reason } return read(window, text, reason) end
    -- The box selects all when it is entered, so the first character replaces what it showed.
    local function Insert(text)
        box:SetText("")
        for index = 1, #text do
            box:SetText(box:GetText() .. text:sub(index, index))
            box.scripts.OnChar(box)
            box.scripts.OnTextChanged(box, true)
            longest = math.max(longest, #box:GetText())
        end
        box.scripts.OnUpdate(box)
    end
    -- A paste over a text that is still being read arrives whole.
    read(frame, H.BUNDLE)
    Check(import.reading ~= nil, "fixture: nothing is being read")
    Insert(H.MODULE)
    Check(seen[1] == H.MODULE, "a paste over another one lost its beginning: " .. tostring(seen[1]))
    H.RunTimers()
    local long = ("0123456789"):rep(300)
    Insert(long)
    Check(seen[1] == long and longest <= 256, "a long paste was cut, or laid out in one piece: " .. longest)
    H.RunTimers()
    Insert(H.BUNDLE)
    H.RunTimers()
    Check(import.found and import.found.kind == "bundle", "a pasted bundle was not read")
    box:SetText("")
    box.scripts.OnTextChanged(box, true)
    box.scripts.OnUpdate(box)
    Check(not import.found and import.text == "" and not frame.next:IsEnabled(), "an emptied box kept its profile")
    local limit = t.suite.SuiteProfiles.maxBytes
    t.suite.SuiteProfiles.maxBytes = 2000
    Insert(long)
    Check(import.kind:GetText() == "This text cannot be imported" and import.detail:GetText() == "Suite profile is too large"
        and not frame.next:IsEnabled(), "a text that is too long gives no reason")
    t.suite.SuiteProfiles.maxBytes, t.suite.InstallerStart.SetImport = limit, read
end

local function Existing(t)
    local switch = MSUF_SwitchProfile
    MSUF_GlobalDB.profiles.Raid = H.SampleFrames("raid")
    t.suite.RootDB.profiles.Raid = t.suite.CopyValue(t.suite.RootDB.profiles.Default)
    local frame, before = H.Begin(t.suite, "existing"), Saved(t.suite)
    local row = frame.existing.rows[2]
    Check(row.caption:GetText() == "Raid" and not frame.next:IsEnabled(), "a missing row or Next without a choice")
    Click(row)
    local source, stored = frame.layoutPreview.source, t.suite.Database.GetProfile("Raid")
    Check(#t.drawn == 1 and source.frames.saved == "raid" and source.profile ~= stored
        and Equal(source.profile.suite.modules, t.suite.ProfileIO.PrepareTable(stored, false).suite.modules), "Raid is not shown")
    Check(Equal(Saved(t.suite), before), "looking at a profile changed something")
    MSUF_SwitchProfile = function() return false, "refused" end
    Click(frame.next)
    Check(Equal(Saved(t.suite), before) and frame.status:GetText() == "refused", "a refused switch changed something or gives no reason")
    -- The other profile may bring its own UI scale, which moves the window.
    local A, switched, fitted = t.suite.InstallerAppearance, false, false
    local fit = A.Fit
    MSUF_SwitchProfile = function(...) switched = true return switch(...) end
    A.Fit = function(...) fitted = switched return fit(...) end
    Click(frame.next)
    MSUF_SwitchProfile, A.Fit = switch, fit
    Check(fitted, "the window is not placed again after the profile's UI scale")
    local now = Completed(t, frame, "Raid")
    Check(Equal(now.frames, before.frames) and Equal(now.modules, before.modules), "using a profile changed its settings")
end

local function Sounds(t)
    local function Heard(what, cue, run)
        t.cues = {}
        run()
        H.RunTimers()
        Check(table.concat(t.cues, ",") == cue, what .. " played: " .. table.concat(t.cues, ","))
    end
    local function Presses(what, cue, button) Heard(what, cue, function() Click(button) end) end
    Heard("opening the setup", "greeting", function() assert(t.suite.Installer.Open()) end)
    Presses("Close", "", MSUFSuiteInstallFrame.close)
    local frame = H.Begin(t.suite, "full")
    Heard("the pointer", "", function()
        for _, button in ipairs({ frame.layoutCards[2], frame.next, frame.back, frame.close }) do
            button.scripts.OnEnter(button)
            button.scripts.OnLeave(button)
        end
    end)
    Presses("a preset", "choose", frame.layoutCards[2])
    Presses("Continue", "step", frame.next)
    Presses("Back", "", frame.back)
    for _ = 1, TO_REVIEW do Presses("Continue", "step", frame.next) end
    Presses("Install", "done", frame.next)
    frame:Hide()
    Paste(t, H.Begin(t.suite, "import"), H.BUNDLE)
    Presses("an import", "done", frame.next)
end

-- What is scheduled when combat starts runs during it, or only after it.
local function Combat(t)
    for _, afterCombat in ipairs({ false, true }) do
        for _, way in ipairs({ "full", "import" }) do
            local frame = H.Begin(t.suite, way)
            if way == "full" then Click(frame.layoutCards[2]) else t.suite.InstallerStart.SetImport(frame, H.BUNDLE) end
            t.count = {}
            H.StartCombat(frame)
            H.combat = not afterCombat
            Check(not frame:IsShown() and #H.timers > 0, way .. ": combat left the window open")
            H.RunTimers()
            Check(not frame:IsShown() and not next(t.count) and not frame.import.found, way .. ": work went on after combat started")
            H.combat = false
        end
    end
end

local modulesKept = true
for _, forever in ipairs({ false, true }) do
    client = forever and "Forever: " or "Retail: "
    for _, block in ipairs({ Cost, PreparedFrames, ReadText, Choices, Stopped, OtherProfile, Meanwhile, Quick, QuickCurrent, DoubleClick, WindowStyle, WholePixels, LastPage, Question, FullScreen, Picture, PasteBox, Existing, Sounds, Combat }) do block(Setup(forever, true)) end
    for _, staged in ipairs({ true, false }) do
        local modules, own = Import(Setup(forever, staged), H.BUNDLE, "Friend", "friend")
        Check(not modules.chat.enabled and modules.minimap.enabled, "a bundle did not bring its modules")
        modules, own = Import(Setup(forever, staged), H.MODULE, "Imported profile", "mine")
        own.chat = modules.chat
        Check(not own.chat.enabled and Equal(modules, own), "one module changed nothing or more than itself")
        modulesKept = Equal(Import(Setup(forever, staged), H.FRAMES, "Friend", "friend")) and modulesKept
    end
    Check(#H.reported == 0, "a client error: " .. tostring(H.reported[1]))
end
assert(modulesKept, "after " .. checks .. " passed checks: a frames-only import does not keep the Suite modules, as its page says")
print("Suite installer flow: " .. checks .. " checks passed")
