local _, P = ...
local Page = P.MacroPage

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, T = P.MacroPage, P.MacroPage.helpers, P.Tr, P.T
    Helpers.Preview = function(ui, y)
        local width = ui.panelWidth or ui.width
        Page.Label(ui, "result-title", Tr("Result"), 16, y, width - 32)
        ui.icon = Page.MacroIcon(ui, 16, y - 30)
        ui.counter = Page.Label(ui, "result-count", "", 78, y - 32, width - 94, T.colors.muted)
        ui.dragLabel = Page.Label(ui, "result-drag", "", 78, y - 55, width - 94, T.colors.muted)
        ui.preview = Page.Label(ui, "result-code", "", 16, y - 90, width - 32, T.colors.text)
        ui.preview:SetHeight(110)
        ui.preview:SetJustifyV("TOP")
        ui.status = Page.Label(ui, "result-status", "", 16, y - 206, width - 32, T.colors.muted)
        local actionsY = y - 240
        if P.Suite.Client.isForever then
            Page.Toggle(ui, "highest-rank", "Auto Rank Up", Page.document.highestRank, 16, actionsY,
                width - 32, function(value) Page.document.highestRank = value Page.Changed(false) end)
            actionsY = actionsY - 38
        end
        local column = math.floor((width - 42) / 2)
        ui.publish = Page.Button(ui, "publish", Page.bound and "Update in WoW macros" or "Add to WoW macros",
            16, actionsY, column, function()
                if Page.bound then Helpers.ConfirmUpdate(ui)
                else Helpers.Publish(false) end
            end)
        T.SkinPrimaryButton(ui.publish)
        Page.Button(ui, "save-draft", "Save draft in MSUF only", 26 + column, actionsY, column, function()
            if Helpers.Saved() then Page.message = "Draft saved in MSUF only" Page.Preview() end
        end)
        local pickup = Page.Button(ui, "pickup", "Put on an action bar", 16, actionsY - 38, column, Page.DragMacro, Page.pickupReady)
        ui.pickup = pickup
        pickup:RegisterForDrag("LeftButton")
        pickup:SetScript("OnDragStart", function() if Page.Active(ui) then Page.DragMacro() end end)
        local iconButton
        iconButton = Page.Button(ui, "icon", "Choose icon", 26 + column, actionsY - 38, column, function()
            Page.Pick(iconButton, "any", function(_, icon)
                Page.document.icon = icon or Page.AUTO_ICON
                Page.Changed(false)
            end)
        end)
        Page.Toggle(ui, "showtooltip", "Show tooltip", Page.document.showTooltip, 16, actionsY - 76, column,
            function(value) Page.document.showTooltip = value Page.Changed(false) end)
        if Page.bound then
            Page.Button(ui, "create-copy", "Add as another WoW macro", 26 + column, actionsY - 76, column,
                function() Helpers.Publish(false) end)
        end
        ui.autoIcon = Page.Button(ui, "icon:auto", "Use spell icon", 16, actionsY - 114, column, function()
            Page.document.icon = Page.AUTO_ICON
            Page.Changed(false)
        end)
        local bottom = Helpers.BindingRow(ui, actionsY - 152, width - 32)
        Page.Card(ui, "result", 8, y + 10, width - 16, y - bottom + 14)
        Page.Preview()
        return bottom
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, Model = P.MacroPage, P.MacroPage.helpers, P.Tr, P.Suite.Macros.Model
    function Page.Preview()
        local ui = Page.ui
        if not ui or not ui.preview or P.Combat() then return end
        Page.RefreshMarkers(ui)
        local body, errorKey, warnings, draftBody = Helpers.Body()
        Page.compiled = body
        local shown = body or draftBody or Page.document.mode == "raw" and Page.document.raw or ""
        ui.preview:SetText(shown)
        local length = Model.Count(shown) or 0
        ui.counter:SetText(string.format(Tr("%d / 255 characters"), length))
        local message = Page.message or errorKey
        if not message and warnings and warnings.multipleActions then message = "Each action follows WoW's cooldown rules" end
        if not message and warnings and warnings.chat then message = "Chat may be restricted during encounters" end
        if not message and Page.document.mode == "consumable" then message = "Prepared outside combat" end
        ui.status:SetText(message and Tr(message) or Tr("Ready"))
        ui.publish:SetEnabled(body ~= nil and Page.document.name ~= "" and not P.Combat())
        local canBind = body ~= nil and Page.document.name ~= ""
        ui.bindClick:SetEnabled(canBind)
        ui.bindKey:SetEnabled(canBind)
        Page.pickupReady = body ~= nil and Page.bound and not Page.dirty
            and Page.publishedStamp == Helpers.Stamp(Page.document, body)
        ui.autoIcon:SetEnabled(Page.document.icon ~= Page.AUTO_ICON)
        if ui.icon then
            ui.icon.texture:SetTexture(Helpers.DisplayIcon(Page.document))
            ui.icon:SetAlpha(Page.pickupReady and 1 or 0.45)
        end
        if ui.dragLabel then ui.dragLabel:SetText(Tr(Page.DragHint())) end
        if ui.pickup then ui.pickup:SetEnabled(Page.pickupReady and not P.Combat()) end
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, T, Macros = P.MacroPage, P.MacroPage.helpers, P.Tr, P.T, P.Suite.Macros
    local Model, Store = Macros.Model, Macros.Store
    Helpers.BuildContent = function(ctx, builder, body)
        if not Helpers.Ready() then return end
        Page.Close()
        Page.document = Page.document or Model.New("spell")
        Page.tab = Page.tab or "rules"
        Page.ui = { ctx = ctx, builder = builder, body = body, pools = {},
            width = math.max(280, body:GetWidth() or P.HM.GetSectionWidth(body) or builder.width or ctx.width or 720) }
        local ui = Page.ui
        ui.origin = CreateFrame("Frame", nil, body)
        ui.origin:SetSize(1, 1)
        ui.origin:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -54)
        body:SetScript("OnEvent", Helpers.Events)
        body:SetScript("OnSizeChanged", function(self, width)
            local ui = Page.ui
            if ui and ui.body == self and self:IsVisible() and not P.Combat()
                and type(width) == "number" and width > 0 and math.abs(ui.width - width) >= 1 then
                ui.width = width
                Page.Render()
            end
        end)
        body:HookScript("OnShow", function(self)
            if P.Combat() or not Page.ui or Page.ui.body ~= self then return end
            self:RegisterEvent("PLAYER_REGEN_DISABLED")
            self:RegisterEvent("UPDATE_MACROS")
            if Page.requestedTab then
                local requested = Page.requestedTab
                Page.requestedTab = nil
                Helpers.ChooseTab(requested)
            end
        end)
        body:HookScript("OnHide", function(self)
            if Page.ui and Page.ui.body == self then Page.Close() end
        end)
        if body:IsVisible() then
            body:RegisterEvent("PLAYER_REGEN_DISABLED")
            body:RegisterEvent("UPDATE_MACROS")
        end
        if P.T.TrackTabLayout then
            P.T.TrackTabLayout(body, function()
                if Page.ui == ui then Page.Render() end
            end)
        end
        P.MenuWorkspace.TrackZoomLayout(ui.origin, function()
            if Page.ui == ui and ui.tabButtons and not P.Combat() then Helpers.LayoutTabs(ui) end
        end)
        P.M.TrackRefresh(ctx, function()
            if Page.ui == ui and not P.Combat() then ui.body:Show() end
        end)
        local requested = Page.requestedTab
        Page.requestedTab = nil
        if requested then Helpers.ChooseTab(requested) else Page.Render() end
    end

end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, Macros = P.MacroPage, P.MacroPage.helpers, P.Tr, P.Suite.Macros
    local Model, Store = Macros.Model, Macros.Store
    Helpers.ChooseTab = function(tab)
        local function Apply()
            if tab == "raw" and Page.document.mode ~= "raw" and not Page.codeEdited then
                local body, _, _, draftBody = Store.Preview(Page.document, true)
                Page.document.raw = body or draftBody or Page.document.raw
            end
            if tab == "consumable" and not Page.document.consumable then
                Page.document.consumable = Model.New("health").consumable
            end
            if tab ~= "library" and Page.document.mode ~= tab then
                Page.document.mode, Page.dirty = tab, true
            end
            Page.tab, Page.message = tab, nil
            Page.Render()
        end
        if tab == "rules" and Page.document.mode == "raw" then
            Page.Confirm("macro-builder", Tr("Return to the saved builder rules? Custom code stays in the Code tab."), Apply, "Return")
        else
            Apply()
        end
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, T, Macros = P.MacroPage, P.MacroPage.helpers, P.Tr, P.T, P.Suite.Macros
    Helpers.LayoutTabs = function(ui)
        local x, y = 16, -16
        for _, button in ipairs(ui.tabButtons) do
            local width = math.min(ui.width - 32, P.MenuWorkspace.TabWidth(button, 68))
            if x > 16 and x + width > ui.width - 16 then x, y = 16, y - 34 end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", ui.body, "TOPLEFT", x, y)
            button:SetWidth(width)
            x = x + width + 8
        end
        local offset = 38 - y
        if ui.tabOffset ~= offset then
            ui.tabOffset = offset
            ui.origin:ClearAllPoints()
            ui.origin:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, -offset)
            if ui.contentBottom then Page.Finish(ui, ui.contentBottom) end
        end
    end

end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, T, Macros = P.MacroPage, P.MacroPage.helpers, P.Tr, P.T, P.Suite.Macros
    local function BuildTabs(ui)
        Helpers.EditorChoices()
        ui.tabButtons = ui.tabButtons or {}
        for index, tab in ipairs(Page.tabs) do
            local button = Page.Button(ui, "tab:" .. tab[1], tab[2], 16, -16, 68,
                function() Helpers.ChooseTab(tab[1]) end)
            P.HM.MarkSegmentChoice(button)
            button:SetActive(Page.tab == tab[1])
            ui.tabButtons[index] = button
        end
        Helpers.LayoutTabs(ui)
    end

    Helpers.Header = function(ui)
        BuildTabs(ui)
        local width, y = ui.width, 0
        local available = width - 32
        Page.Label(ui, "quick:title", Tr("Quick start"), 16, y, width - 32, T.colors.muted)
        y = y - 23
        local quickMinWidth = 108
        if T.MeasureTabWidth then
            for _, entry in ipairs(Page.quick) do
                quickMinWidth = math.max(quickMinWidth, T.MeasureTabWidth(Tr(entry[2])) + 4)
            end
        end
        local columns = math.max(1, math.min(#Page.quick, math.floor((available + 5) / (quickMinWidth + 5))))
        local quickWidth = math.floor((available - (columns - 1) * 5) / columns)
        for i, entry in ipairs(Page.quick) do
            local x, row = 16 + ((i - 1) % columns) * (quickWidth + 5), math.floor((i - 1) / columns)
            local button = Page.Button(ui, "quick:" .. entry[1], entry[2], x, y - row * 32, quickWidth,
                function() Helpers.New(entry[1]) end)
            button:SetActive(Page.template == entry[1])
        end
        y = y - math.ceil(#Page.quick / columns) * 32 - 10
        local column = math.floor((width - 42) / 2)
        if Page.tab == "rules" then
            Helpers.SpellTools(ui, y, column)
            y = y - 35
        end
        local templates = { { value = "", text = Tr("Choose a template") } }
        for _, entry in ipairs(Macros.Templates) do templates[#templates + 1] = { value = entry.id, text = Tr(entry.label) } end
        Page.Select(ui, "template", "More templates", templates, Page.template or "", 16, y, column,
            function(id) if id ~= "" then Helpers.New(id) end end)
        Page.Button(ui, "new", "New macro", 26 + column, y - 23, column, function() Helpers.New("spell") end)
        y = y - 61
        Page.Edit(ui, "name", "Name (up to 16 characters)", Page.document.name, 16, y, column, function(value)
            Page.document.name, Page.message = value, nil
            Page.Changed(false)
        end):SetMaxLetters(16)
        Page.Select(ui, "scope", "Save for", Page.scopes, Page.document.scope, 26 + column, y, column,
            function(value) Page.document.scope = value Page.Changed(false) end)
        return y - 70
    end

end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, Macros = P.MacroPage, P.MacroPage.helpers, P.Tr, P.Suite.Macros
    local Model, Store = Macros.Model, Macros.Store
    function Page.Load(id)
        local function Apply()
            local document = Store.Get(id)
            if not document then return end
            Page.document, Page.id, Page.template = document, id, nil
            Page.codeEdited = document.raw ~= ""
            Page.bound, Page.dirty, Page.message = document.published == true, false, nil
            Helpers.BindPublished(document)
            Page.tab = document.mode == "consumable" and "consumable" or document.mode == "raw" and "raw" or "rules"
            Page.Render()
        end
        if Page.dirty then Page.Confirm("macro-open", Tr("Discard unsaved changes?"), Apply, "Discard") else Apply() end
    end

    Helpers.New = function(templateID, prepare, publish)
        local function Apply()
            Page.document = Model.New(templateID)
            Page.codeEdited = false
            Page.id, Page.bound, Page.dirty, Page.message = nil, false, false, nil
            Page.publishedStamp = nil
            Page.template = templateID
            Page.tab = Page.document.mode == "consumable" and "consumable" or "rules"
            if prepare then prepare(Page.document) end
            Page.Render()
            if publish then Helpers.Publish(false) end
        end
        if Page.dirty then Page.Confirm("macro-new", Tr("Discard unsaved changes?"), Apply, "Discard") else Apply() end
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers = P.MacroPage, P.MacroPage.helpers
    local function MacroName(spellName)
        local letters = 0
        for start in spellName:gmatch("()[^\128-\191]") do
            if letters == 16 then return (spellName:sub(1, start - 1):gsub("%s+$", "")) end
            letters = letters + 1
        end
        return spellName
    end

    local function NewSpell(value, _, name, publish)
        Helpers.New("spell", function(document)
            document.name = MacroName(name)
            document.steps[1].branches[1].value = value
            Page.dirty = true
        end, publish)
    end

    Helpers.SpellTools = function(ui, y, column)
        local choose
        choose = Page.Button(ui, "spellbook:choose", "From spellbook", 16, y, column, function()
            Page.Pick(choose, "spell", NewSpell, function(value, icon, name) NewSpell(value, icon, name, true) end)
        end)
        local drop = Page.Button(ui, "spellbook:drop", "Drop spell here", 26 + column, y, column)
        drop.action = Page.SpellDrop(ui, drop, NewSpell)
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Helpers = Page.helpers
    function Page.Render()
        local ui = Page.ui
        if not ui or P.Combat() then return end
        Page.Begin(ui)
        ui.offsetX, ui.panelWidth = 0, nil
        local y = Helpers.Header(ui)
        if Page.tab == "library" then
            ui.preview = nil
            Page.RenderLibrary(ui, y, ui.width)
            return
        end
        local top = y
        local editorWidth = ui.width >= 980 and math.floor((ui.width - 24) * 0.60) or ui.width
        if Page.tab == "rules" then
            y = Page.RenderRules(ui, y, editorWidth)
        elseif Page.tab == "consumable" then
            y = Page.RenderConsumables(ui, y, editorWidth)
        else
            Page.Edit(ui, "raw-code", "Macro code", Page.document.raw, 16, y, editorWidth - 32, function(value)
                Page.document.raw, Page.message = value, nil
                Page.codeEdited = true
                Page.Changed(false)
            end, true)
            y = y - 196
        end
        if editorWidth ~= ui.width then
            ui.offsetX = editorWidth + 24
            ui.panelWidth = ui.width - ui.offsetX
            y = math.min(y, Helpers.Preview(ui, top))
        else
            y = Helpers.Preview(ui, y - 14)
        end
        ui.offsetX, ui.panelWidth = 0, nil
        Page.Finish(ui, y)
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Helpers, Tr, Store = Page.helpers, P.Tr, P.Suite.Macros.Store
    Helpers.ConfirmUpdate = function(ui)
        local document, id = Page.document, Page.id
        local target, errorKey, changed = Store.PrepareUpdate(id)
        if not target then Page.Error(errorKey) return end
        if target.scope ~= document.scope then Page.Error("Save a new macro to change its storage scope") return end
        local prompt = changed and Tr("The WoW macro \"%s\" changed. Replace it with this draft?"):format(target.name)
            or Tr("Replace the linked WoW macro?")
        Page.Confirm("macro-publish", prompt, function()
            if Page.Active(ui) and Page.document == document and Page.id == id and Page.tab ~= "library" then
                Helpers.Publish(true, target)
            end
        end, "Replace")
    end

    Helpers.Publish = function(replace, updateTarget)
        local id = Helpers.Saved()
        if not id then return end
        local ok, errorKey = Store.Publish(id, replace, updateTarget)
        if updateTarget and errorKey == "The WoW macro changed; import it again before replacing it" then
            errorKey = "The WoW macro changed again. Click Update in WoW macros to retry."
        end
        if not ok then Page.Error(errorKey) return end
        Page.bound, Page.message = true, "Macro saved to WoW"
        Helpers.BindPublished(Page.document)
        Page.Render()
        return true
    end

    Helpers.BindPublished = function(document)
        Page.publishedStamp = nil
        local body = Store.Preview(document)
        if not body then return end
        for _, native in ipairs(Store.Native()) do
            if native.name == document.name and native.scope == document.scope and native.icon == document.icon
                and native.body == body then Page.publishedStamp = Helpers.Stamp(document, body) break end
        end
    end

    Helpers.Events = function(frame, event)
        if not Page.ui or Page.ui.body ~= frame then return end
        if event == "PLAYER_REGEN_DISABLED" then
            Page.Close()
            frame:Hide()
        elseif event == "UPDATE_MACROS" and Page.tab == "library" then
            Page.LibraryRefresh()
        end
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, Tr, T, Macros = P.MacroPage, P.MacroPage.helpers, P.Tr, P.T, P.Suite.Macros
    local Model, Store = Macros.Model, Macros.Store
    Page.quick = { { "mouseover", "Mouseover healing" }, { "mouseover-harm", "Mouseover attack" },
        { "focus", "Focus" }, { "self", "Self" },
        { "sequence", "Sequence" }, { "health", "Consumables" } }
    Page.scopes = { { value = "character", text = Tr("This character") }, { value = "account", text = Tr("All characters") } }

    function Page.Finish(ui, y)
        ui.contentBottom = y
        local height = math.max(320, (ui.tabOffset or 54) - y + 16)
        -- FinishSection uses the previous height to resize the page's scroll content.
        P.HM.SetSectionCursor(ui.body, -height + 16)
        ui.builder:FinishSection(ui.body, 16)
    end

    Helpers.Saved = function()
        local id, errorKey = Store.Save(Page.document, Page.id)
        if not id then Page.Error(errorKey) return nil end
        Page.id, Page.dirty = id, false
        return id
    end

    -- What the macro needs before it can go on an action bar: the WoW macro, made or brought up to date.
    function Page.DragHint()
        if Page.pickupReady then return "Drag to an action bar" end
        return Page.bound and "Update in WoW macros first" or "Add to WoW macros first"
    end

    function Page.DragMacro()
        if not Page.Active(Page.ui) then return end
        if not Page.pickupReady then Page.Error(Page.DragHint()) return end
        local ok, errorKey = Store.Pickup(Page.id)
        if not ok then Page.Error(errorKey) end
    end

    Helpers.Ready = function()
        if P.Combat() then return false end
        if not P.Suite.Client.IsAddOnLoaded("MSUF_Suite_QualityOfLife") then C_AddOns.LoadAddOn("MSUF_Suite_QualityOfLife") end
        return true
    end

    Helpers.Body = function()
        return Store.Preview(Page.document)
    end

    Helpers.Stamp = function(document, body)
        if not body then return nil end
        return document.name .. "\0" .. document.scope .. "\0" .. tostring(document.icon) .. "\0" .. body
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Helpers, Tr, Native = Page.helpers, P.Tr, P.Suite.Macros.Native
    local capture

    local function StopCapture(owner)
        if not capture or owner and capture.button ~= owner then return end
        local button, label = capture.button, capture.label
        capture = nil
        button:SetScript("OnKeyDown", nil)
        button:EnableKeyboard(false)
        button:SetPropagateKeyboardInput(true)
        button:RegisterForClicks("LeftButtonUp")
        button:SetText(Tr(label))
    end

    Helpers.StopBindingCapture = StopCapture

    local function HandleInput(raw, isMouse, mouseInput)
        local session = capture
        if not session or not P.Suite.Public(raw) then return end
        if not Page.Active(session.ui) or raw == "ESCAPE" then StopCapture() return end
        if isMouse ~= session.isMouse then return end
        local input = mouseInput or Native.BindingInput(raw, isMouse)
        if not input then return end
        if Native.IsReservedClick(input) then
            Page.Error("Hold Shift, Ctrl or Alt to bind left or right click.")
            return
        end
        StopCapture()
        local expected, errorText = Native.BindingState(input)
        if not expected then Page.Error(errorText) return end
        local label = Native.BindingLabel(input)
        local document = Page.document
        local stamp = Helpers.Stamp(document, Helpers.Body())
        local function Apply()
            if Page.tab ~= "library" and stamp and stamp == Helpers.Stamp(Page.document, Helpers.Body()) then
                Helpers.ApplyBinding(input, expected, label)
            end
        end
        Helpers.ConfirmBinding(input, expected, label, Apply)
    end

    Helpers.CaptureBindingInput = function(ui, button, mouse, label, prompt, isMouse, mouseInput)
        if capture and capture.button == button then
            if isMouse then return HandleInput(mouse, true, mouseInput) end
            return StopCapture()
        end
        if not Page.Active(ui) then return end
        StopCapture()
        for _, edit in pairs(ui.pools.edit or {}) do edit:ClearFocus() end
        capture = { ui = ui, button = button, label = label, isMouse = isMouse }
        if mouseInput and mouseInput.modifiers ~= 0 then
            return HandleInput(mouse, true, mouseInput)
        end
        button:SetText(Tr(prompt))
        if isMouse then button:RegisterForClicks("AnyUp") end
        button:SetScript("OnKeyDown", function(self, key)
            if isMouse then self:SetPropagateKeyboardInput(P.Suite.Public(key) and key ~= "ESCAPE") end
            HandleInput(key, false)
        end)
        button:SetPropagateKeyboardInput(isMouse)
        button:EnableKeyboard(true)
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Helpers, Tr, Macros = Page.helpers, P.Tr, P.Suite.Macros
    local Native, Store = Macros.Native, Macros.Store
    Helpers.ApplyBinding = function(input, expected, label)
        local state, errorText = Native.CheckBinding(input, expected)
        if not state then Page.Error(errorText) return end
        if not Page.pickupReady and not Helpers.Publish(Page.bound) then return end
        local entry
        entry, errorText = Store.ResolvePublished(Page.id)
        if not entry then Page.Error(errorText) return end
        local ok
        ok, errorText = Native.ApplyBinding(input, expected, entry)
        Page.Error(ok and Tr("Macro bound to %s."):format(label) or errorText)
    end

    Helpers.ConfirmBinding = function(input, expected, label, apply)
        if expected.occupied then
            Page.Confirm("macro-binding", Tr("Replace the existing binding for %s?"):format(label), apply, "Replace")
        else
            apply()
        end
    end

    local function BindingButton(ui, key, label, prompt, y, width, isMouse)
        local button = Page.Button(ui, key, label, 16, y, width)
        if not button.macroBindingInput then
            button.macroBindingInput = true
            local mouseInput
            if isMouse then
                button:HookScript("OnMouseDown", function(_, mouse) mouseInput = Native.BindingInput(mouse, true) end)
            end
            button:SetScript("OnClick", function(self, mouse)
                local input = mouseInput
                mouseInput = nil
                if isMouse and not input then input = Native.BindingInput(mouse, true) end
                Helpers.CaptureBindingInput(ui, self, mouse, label, prompt, isMouse, input)
            end)
            button:RegisterForClicks("LeftButtonUp")
            button:HookScript("OnHide", function(self)
                mouseInput = nil
                Helpers.StopBindingCapture(self)
            end)
        end
        return button
    end

    Helpers.BindingRow = function(ui, y, width)
        ui.bindClick = BindingButton(ui, "bind-click", "Bind a click on unit frames", "Click here with a mouse button (Esc)", y, width,
            true)
        ui.bindKey = BindingButton(ui, "bind-key", "Bind keyboard shortcut", "Press a key. Escape cancels.", y - 32, width, false)
        ui.restoreClicks = Page.Button(ui, "restore-clicks", "Restore plain left and right click", 16, y - 64, width,
            Helpers.RestorePlainClicks)
        return y - 99
    end
end

Page.helpers.RestorePlainClicks = function()
    local Macros = P.Suite.Macros
    local entry = Page.id and Macros.Store.ResolvePublished(Page.id)
    local ok, errorKey = Macros.Native.RemoveBindings(entry, true)
    Page.Error(ok and "Plain left and right click restored." or errorKey)
end

Page.helpers.EditorChoices = function()
    if Page.tabs then return end
    Page.tabs = { { "rules", "Builder" }, { "consumable", "Consumables" }, { "library", "My macros" }, { "raw", "Code" } }

end

local function Search(ctx)
    Page.helpers.EditorChoices()
    for _, tab in ipairs(Page.tabs) do
        ctx.searchRows[#ctx.searchRows + 1] = { pageKey = "suite_macros",
            label = P.Tr(tab[2]), kind = "section", section = P.Tr("Macros"),
            prepareKind = "suiteMacroTab", prepareValue = tab[1], keywords = { "macro", "macros", "sequence", "consumable", P.Tr(tab[2]) } }
    end
end

function Page.PrepareSearch(tab)
    if tab ~= "rules" and tab ~= "consumable" and tab ~= "library" and tab ~= "raw" then return end
    Page.requestedTab = tab
    if Page.initialized and Page.Active(Page.ui) then
        Page.requestedTab = nil
        Page.helpers.ChooseTab(tab)
    end
end

local function Build(ctx)
    if ctx.searchRows then Search(ctx) return end
    if P.Combat() then return end
    if not Page.initialized then
        for _, initialize in ipairs(Page.initializers) do initialize() end
        Page.initializers, Page.initialized = nil, true
    end
    local builder = P.W.PageBuilder(ctx)
    local body = builder:Section(P.Tr("Macros"), 650)
    if body.title then body.title:Hide() end
    Page.helpers.BuildContent(ctx, builder, body)
end

P.RegisterPage({ key = "suite_macros", label = "Macros", title = "Macros", build = Build,
    icon = { 7, 1 }, nav = "general", navOrder = 2, aliases = { "macro", "macros", "sequence", "consumables", "makros" } })
